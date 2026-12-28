#!/usr/bin/env python3
"""Run the native macOS ARM64 qualification groups against an installed SDK."""

from __future__ import annotations

import argparse
from datetime import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import time


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
SUITE = ROOT / "qualification/suite"
SCRIPTS = SUITE / "scripts"
SHELL_GATES = {
    "service": "service_regressions_gate",
    "forms": "forms_gate",
    "namespace": "namespace_scope_gate",
    "monitor": "monitor_gate",
    "exceptions": "exception_capture_gate",
    "rtti": "rtti_gettypes_gate",
    "extra": "extra_corpus",
}
GENERATORS = ("devil", "modes", "env", "stress", "reject", "finalization", "zeroext", "topology", "plant")
GROUPS = ("tools", "optimizer", "chimera", "resident", "ownership", "native", "memory", "compat", "fixtures", "mega", "repairs", "tracker", "posix", "api", "surface", "rtl", *SHELL_GATES, *GENERATORS)


def namespace_config(sdk: Path, config: Path, out: Path) -> Path:
    # The fallback test needs ScopeX.Collections, not the macOS system unit Collections.
    units, = (sdk / "lib/fpc").glob("*/units/aarch64-darwin")
    paths = [f"-Fu{d}" for d in sorted(units.iterdir()) if d.is_dir() and d.name != "univint"]
    target = out / "namespace.cfg"
    with target.open("w") as stream:
        for line in config.read_text().splitlines():
            if line.startswith("-Fu") and line.endswith("/units/$FPCTARGET/*"):
                line = "\n".join(paths)
            print(line, file=stream)
    return target


def command(group: str, sdk: Path, out: Path, jobs: int) -> list:
    fpc, cfg = sdk / "bin/fpc", sdk / "etc/moon-base.cfg"
    py = [sys.executable, "-Bu"]
    run_id = out.name
    work = out / group
    mm = ROOT / "qualification/memory-manager"
    if group in ("chimera", "resident"):
        script = "run_chimera_gate.py" if group == "chimera" else "run_devil_resident_gate.py"
        return [*py, SCRIPTS / script, "--work", work, "--report", out / f"{group}.json"]
    if group == "optimizer":
        return [*py, HERE / "optimizer.py", fpc]
    if group == "native":
        return [*py, HERE / "native_suite.py", "--sdk", sdk]
    if group == "memory":
        return [*py, mm / "darwin_arm64_gate.py", fpc, "--full"]
    if group == "ownership":
        system, = (sdk / "lib/fpc").glob("*/units/aarch64-darwin/rtl/system.o")
        return [*py, mm / "check_ownership.py", system]
    if group in ("compat", "tools"):
        return [*py, HERE / "native_suite.py", "--sdk", sdk, "--" + group]
    if group in SHELL_GATES:
        if group == "namespace":
            cfg = namespace_config(sdk, cfg, out)
        return ["bash", SCRIPTS / f"run_{SHELL_GATES[group]}.sh", fpc, cfg, run_id]
    if group == "api":
        return ["bash", SCRIPTS / "run_rtl_api_surface_gate.sh", run_id]
    if group == "posix":
        return [*py, HERE / "abi.py", "--sdk", sdk, "--out", work]
    if group == "surface":
        return [*py, HERE / "rtl_surface.py", sdk]
    if group == "rtl":
        return [*py, ROOT / "RTL-test/run.py", "--jobs", jobs]
    if group in ("fixtures", "mega"):
        return [*py, SUITE / "runner.py", group, "--run-id", f"{run_id}-{group}",
                "--compiler", "moonbot-compiler-beta", "--option", "O2", "--option", "O3"]
    if group == "tracker":
        return [*py, SCRIPTS / "run_issue_tracker_corpus.py", "--fpc", fpc, "--fpc-config", cfg,
                "--output", work, "--enforce", "--jobs", jobs]
    if group == "repairs":
        return [*py, SCRIPTS / "run_win64_repair_gate.py", fpc, cfg, ROOT, run_id]
    name = group if group in ("devil", "plant", "topology") else "devil_" + group
    cmd = [*py, SCRIPTS / f"run_{name}_gate.py", "--work", work]
    if group != "zeroext":
        cmd += ["--report", out / f"{group}.json"]
    if group in ("topology", "modes"):
        cmd += ["--jobs", jobs]
    if group == "devil":
        cmd += ["--cases", 200, "--seeds", "1,2,3", "--layers", "all", "--jobs", 1,
                "--ppu-reuse", "--program-timeout", 300, "--wall-budget", 1700]
    if group == "stress":
        cmd += ["--cases", 30]
    return cmd


def process_tree(parent: int) -> dict[int, int]:
    # Individual tests and their compilers may create separate process groups.
    table = subprocess.check_output(["ps", "-axo", "pid=,ppid=,rss="], text=True, timeout=10)
    rows = [tuple(map(int, line.split())) for line in table.splitlines()]
    processes = {parent}
    while True:
        before = len(processes)
        processes.update(pid for pid, ppid, rss in rows if ppid in processes)
        if len(processes) == before:
            break
    return {pid: rss for pid, ppid, rss in rows if pid in processes}


def run(group: str, args: list[str], out: Path) -> dict:
    budget = {"devil": 1800, "resident": 1600, "chimera": 1000, "rtl": 1200, "topology": 1000}.get(group, 600)
    limit = 4_500_000 if group in ("forms", "devil") else 1_900_000
    log = out / f"{group}.log"
    started = time.monotonic()
    reason = ""
    print(f"START {group} budget={budget}s log={log}", flush=True)
    with log.open("wb") as stream, subprocess.Popen(
        args, cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT, start_new_session=True,
    ) as child:
        try:
            while child.poll() is None:
                if time.monotonic() - started > budget:
                    reason = "wall timeout"
                    break
                if any(rss > limit for rss in process_tree(child.pid).values()):
                    reason = "process memory limit"
                    break
                time.sleep(0.3)
        finally:
            if child.poll() is None:
                # A nested gate can have its own session. Include its descendants.
                for pid in process_tree(child.pid):
                    try:
                        os.kill(pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                child.wait(timeout=10)
    elapsed = round(time.monotonic() - started, 2)
    status = "FAIL" if child.returncode or reason else "PASS"
    print(f"{status} {group} {elapsed}s {reason}".rstrip(), flush=True)
    lines = log.read_text(errors="replace").splitlines()
    if lines:
        print("\n".join(lines[-6:] if status == "FAIL" else lines[-1:]), flush=True)
    return dict(group=group, command=args, seconds=elapsed, status=status, exit=child.returncode, reason=reason)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sdk", required=True, type=Path)
    parser.add_argument("--run-id", default=datetime.now().strftime("darwin-%Y%m%d-%H%M%S"))
    parser.add_argument("--jobs", type=int, choices=range(1, 5), default=2)
    parser.add_argument("groups", nargs="*", help="Default: all of " + ", ".join(GROUPS))
    args = parser.parse_args()
    if sys.platform != "darwin" or os.uname().machine != "arm64":
        parser.error("native macOS ARM64 required")
    if not re.fullmatch("[a-zA-Z0-9_-]+", args.run_id):
        parser.error("invalid run identifier")
    groups = args.groups or GROUPS
    if not set(groups) <= set(GROUPS) or len(set(groups)) != len(groups):
        parser.error("unknown or repeated group")
    sdk = args.sdk.resolve(strict=True)
    fpc = sdk / "bin/fpc"
    if [subprocess.check_output([fpc, flag], text=True, timeout=10).strip()
            for flag in ("-iTP", "-iTO")] != ["aarch64", "darwin"]:
        parser.error("the SDK must target aarch64-darwin")
    out = SUITE / "results/runs" / args.run_id
    out.mkdir(parents=True)
    os.environ["PATH"] = str(sdk / "bin") + os.pathsep + os.environ["PATH"]
    os.environ.update(MOONBOT_TOOLCHAIN=str(sdk), TMPDIR=str(out), PYTHONDONTWRITEBYTECODE="1")
    inputs = {str(f): hashlib.sha256(f.read_bytes()).hexdigest()
              for f in (fpc, sdk / "etc/moon-base.cfg", sdk / "etc/fpc.cfg", Path(__file__))}
    report = dict(sdk=str(sdk), inputs=inputs, planned=groups, results=[])
    result_file = out / "report.json"
    for group in groups:
        cmd = list(map(str, command(group, sdk, out, args.jobs)))
        report["results"].append(run(group, cmd, out))
        result_file.write_text(json.dumps(report, indent=2) + "\n")
    print("REPORT", result_file)
    return int(any(row["status"] != "PASS" for row in report["results"]))


if __name__ == "__main__":
    raise SystemExit(main())
