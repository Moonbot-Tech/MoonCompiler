#!/usr/bin/env python3
"""Quick native Darwin Pulse coverage, without x86 placement or cycle claims."""
import argparse
import json
import os
import subprocess
import platform
from pathlib import Path

import pulse


def build(name, source, sdk, orm, output):
    dest = output / name
    dest.mkdir(parents=True, exist_ok=True)
    paths = [pulse.COMMON, pulse.PERF_ROOT / "abi", pulse.PERF_ROOT / "hot-rtl"]
    if name == "trade-feed":
        paths += [pulse.PERF_ROOT / "product-forms", orm / "core"]
    if name in ("heartbeat", "mormot-json", "zlib"):
        paths += [orm / d for d in ("core", "lib", "net", "crypt", "db", "rest", "orm", "app")]
        paths += [sdk / "runtime/mormot"]
    cmd = [sdk / "bin/fpc", "-B", "-vew", "-dRELEASE", "-O3", f"@{pulse.MINMAX_CONFIG}", "-Xs-",
           "-dPULSE_DARWIN_ARM64", f"-FE{dest}", f"-FU{dest}"]
    if name == "threads":
        cmd += ["-dFPCMM_SMALLPOOL_REUSE_TEST", "-dFPCMM_MEDIUMLASTFREE_TEST"]
    for path in paths:
        cmd += [f"-Fu{path}", f"-Fi{path}"]
    cmd += [f"-Fi{orm}", f"-Fl{orm}/static/aarch64-darwin", f"-Fl{orm.parent}/static/aarch64-darwin"]
    with (dest / "build.log").open("w") as log:
        subprocess.run(cmd + [source], cwd=source.parent, stdout=log, stderr=subprocess.STDOUT,
                       timeout=180, check=True)
    return dest / source.stem


def execute(exe, mode):
    log = exe.parent / (mode + ".log")
    with log.open("w") as output:
        env = {k: v for k, v in os.environ.items() if not k.startswith("PULSE_")}
        if exe.stem in {"pulse_mm", "pulse_mm_lifetime"}:
            env["PULSE_MEMORY_COOLDOWN_MS"] = "100"
        subprocess.run([exe, mode, "all"], cwd=exe.parent, stdout=output,
                       stderr=subprocess.STDOUT, env=env, timeout=240, check=True)
    lines = log.read_text().splitlines()
    if not lines or not lines[-1].startswith("PULSE_END ") or not lines[-1].endswith(" status=PASS"):
        raise ValueError("missing completion")
    return lines


def measure(exe):
    rows = [pulse.parse_fields(x) for x in execute(exe, "list") if x.startswith("PULSE_CASEDEF ")]
    cases = {row["case"]: row for row in rows}
    if not cases or len(cases) != len(rows):
        raise ValueError("missing or duplicate cases")
    results = {}
    for line in execute(exe, "quick"):
        if not line.startswith(("PULSE_CASE ", "PULSE_SAMPLE ")):
            continue
        row = pulse.parse_fields(line)
        case = row["case"]
        if case not in cases or row["program"] != cases[case]["program"]:
            raise ValueError("unexpected case " + case)
        if line.startswith("PULSE_CASE "):
            if case in results or int(row["samples"]) != 17 or min(int(row["iterations"]), int(row["operations"])) <= 0:
                raise ValueError("invalid case " + case)
            results[case] = dict(row, measurements=[])
            continue
        info = results[case]
        samples = info["measurements"]
        if (int(row["sample"]) != len(samples) + 1 or
                any(row[k] != info[k] for k in ("iterations", "operations")) or
                any(int(row[k]) <= 0 for k in ("wall_ns", "thread_cpu_ns", "process_cpu_ns", "resident_bytes",
                                              "footprint_before", "footprint_after", "peak_footprint")) or
                not row["digest"] or (samples and row["digest"] != samples[0]["digest"])):
            raise ValueError("invalid sample " + line)
        samples.append(row)
    if cases.keys() != results.keys() or any(len(v["measurements"]) != int(v["samples"]) for v in results.values()):
        raise ValueError("incomplete run")
    if exe.stem in {"pulse_mm", "pulse_mm_lifetime"} and any(
            int(v["measurements"][-1]["footprint_cooled"]) <= 0 for v in results.values()):
        raise ValueError("missing cooldown footprint")
    if exe.stem == "pulse_calibration" and {k: v["oracle"] for k, v in results.items()} != {
        "asm-dependent-add": "123456789ABCE710",
        "asm-mixed-integer": "68EFC0008B1CE32D",
        "asm-memory-read-64m": "0CEF650D5E400000",
        "asm-memory-write-64m": "D1B54A32D1A2ED04",
    }:
        raise ValueError("incorrect one-iteration assembly result")
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("sdk", type=Path)
    parser.add_argument("orm", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    output = args.output.resolve()
    sdk, orm = args.sdk.resolve(), args.orm.resolve()
    if platform.system() != "Darwin" or platform.machine() != "arm64":
        parser.error("native Apple ARM64 required")
    system, = (sdk / "lib/fpc").glob("*/units/aarch64-darwin/rtl/system.o")
    files = [sdk / "bin/ppca64", sdk / "etc/fpc.cfg", sdk / "runtime/mm/mormot.core.fpcx64mm.pas", system]
    results = {"sdk": str(sdk), "orm": str(orm), "macos": platform.mac_ver()[0],
               "minmax_config_sha256": pulse.sha256(pulse.MINMAX_CONFIG),
               "sha256": {str(p.relative_to(sdk)): pulse.sha256(p) for p in files}, "programs": {}, "errors": {}}
    for name, source in pulse.PROGRAMS.items():
        try:
            exe = build(name, source, sdk, orm, output)
            cases = measure(exe)
            results["programs"][name] = {"sha256": pulse.sha256(exe), "cases": cases}
            print(name, len(cases), flush=True)
        except (OSError, KeyError, ValueError, subprocess.SubprocessError) as exc:
            results["errors"][name] = str(exc)
            print("FAILED", name, str(exc)[:120], flush=True)
    (output / "result.json").write_text(json.dumps(results, indent=2))
    if results["errors"]:
        raise SystemExit("Failed programs: " + ", ".join(results["errors"]))
    print("DARWIN_PULSE_QUICK_PASS", len(results["programs"]), "programs",
          sum(len(p["cases"]) for p in results["programs"].values()), "cases")


if __name__ == "__main__":
    main()
