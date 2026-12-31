#!/usr/bin/env python3
"""Check that strength reduction evaluates a for-loop start only once."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
EXPECTED = "one 18 1 12\ntwo 36 1\nmemory 18 2\nempty 0 1\nplain 18\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    bin_dir = ROOT / "toolchain/bin"
    parser.add_argument("--compiler", type=Path, default=bin_dir / (
        "x86_64-win64/ppcx64.exe" if os.name == "nt" else "ppcx64"))
    parser.add_argument("--config", type=Path, default=bin_dir / (
        "x86_64-win64/moon-base.cfg" if os.name == "nt" else "../etc/moon-base.cfg"))
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    output = (args.output or Path(tempfile.mkdtemp(prefix="loop_induction_"))).resolve()
    output.mkdir(parents=True, exist_ok=True)
    compiler = args.compiler.resolve()
    config = args.config.resolve()
    source = HERE / "seed_once.pas"
    for mode in ("O-", "O2", "O3"):
        directory = output / mode
        directory.mkdir()
        cmd = [str(compiler), "-n", "@" + str(config), "-" + mode, "-al",
               "-FU" + str(directory), "-FE" + str(directory), str(source)]
        run = subprocess.run(cmd, cwd=directory, capture_output=True, text=True, timeout=120)
        (directory / "build.log").write_text(run.stdout + run.stderr)
        if run.returncode:
            raise RuntimeError(f"{mode} build failed: {directory / 'build.log'}")
        exe = directory / ("seed_once.exe" if os.name == "nt" else "seed_once")
        run = subprocess.run([str(exe)], cwd=directory, capture_output=True, text=True, timeout=30)
        (directory / "run.log").write_text(run.stdout + run.stderr)
        if run.returncode or run.stdout != EXPECTED:
            raise RuntimeError(f"{mode} changed loop semantics: {directory / 'run.log'}")
        if mode == "O3":
            asm = (directory / "seed_once.s").read_text()
            marker = re.search(r"(?m)^P\$SEED_ONCE_\$\$_ONEINDUCTION\$[^:]*:", asm)
            if not marker:
                raise RuntimeError("missing OneInduction assembly")
            body = asm[marker.end():].split("\n.section ", 1)[0]
            if len(re.findall(r"(?m)^\s*call\s+.*TAKESTART", body)) != 1 or re.search(r"\bimul", body):
                raise RuntimeError("O3 lost the single-call strength-reduced loop")
    (output / "identity.json").write_text(json.dumps({
        str(path): hashlib.sha256(path.read_bytes()).hexdigest()
        for path in (compiler, config, source)
    }, indent=2))
    print(f"LOOP INDUCTION GATE: PASS O- O2 O3; evidence {output}")


if __name__ == "__main__":
    main()
