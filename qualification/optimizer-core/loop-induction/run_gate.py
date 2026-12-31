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
EXPECTED = "one 18 1 12\ncontinue 12 1 12\ntwo 36 1\nmemory 18 2\nempty 0 1\nplain 18\n"
CASES = {
    "AliasStart": "alias 18\ndirect 18\n",
    "AliasedScale": "distinct 18 3\nshared 30 5\n",
    "BoundChangesStart": "field 18\n18/2\n18/2\n18/2\n",
    "BoundConsumer": "upper 21\nlower 18\n",
    "BoundProduct": "21\n",
    "ConditionalTrap": "false 0\ntrue ERangeError\nseen ERangeError/1\ndata 18\n",
    "ExternalAlias": "both 18\ncounter 18\nstart 18\n",
    "FactorWeights": (
        "empty 0 0\nempty-one ERangeError\nconditional-false 0\n"
        "conditional-true ERangeError\nbefore ERangeError/1\nshort ERangeError\n"
        "good 8 48 48 32 48\nprefix 48 8 24 48\nalias 56 5\n"
        "bound 96 11 1 1\nscalar 48\nmany 144\nchecked EIntOverflow\n"
    ),
    "FirstChangesLast": "0=18/1\n1=18/1\n3=18/1\n5=18/1\n",
    "LocalBoundChangesBase": "30\n",
    "LoopArray": "up 30 1 5\ndown 30 1 5\nstart 30 1 5\n",
    "LoopLimit": "up 30 1 5\ndown 30 1 5\nstart 30 1 5\n",
    "MulSeeds": "48/1\n",
    "NestedBounds": "198\n",
    "SelfStart": "18\n15\n15\n",
    "StartSaved": "dynamic 18\nfixed 18\nsaved 18\n",
    "TrapOrderDistinct": "first ERangeError\nsecond EIntOverflow\n",
    "TwoMul": "36/1\n",
}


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
    step_source = ROOT / "tests/test/tforstep10.pp"
    unit_source = HERE / "cases" / "ppu_unit" / "BoundChangesStartUnit.pas"
    for mode in ("O-", "O2", "O3", "O4"):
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
        step_cmd = [*cmd[:-1], str(step_source)]
        run = subprocess.run(step_cmd, cwd=directory, capture_output=True, text=True, timeout=120)
        (directory / "step-build.log").write_text(run.stdout + run.stderr)
        if run.returncode:
            raise RuntimeError(f"{mode} runtime step build failed: {directory / 'step-build.log'}")
        step_exe = directory / ("tforstep10.exe" if os.name == "nt" else "tforstep10")
        run = subprocess.run([str(step_exe)], cwd=directory, capture_output=True, text=True, timeout=30)
        (directory / "step-run.log").write_text(run.stdout + run.stderr)
        if run.returncode:
            raise RuntimeError(f"{mode} runtime step changed: {directory / 'step-run.log'}")
        run = subprocess.run([*cmd[:-1], str(unit_source)], cwd=directory,
                             capture_output=True, text=True, timeout=120)
        (directory / "bound-unit-build.log").write_text(run.stdout + run.stderr)
        if run.returncode:
            raise RuntimeError(f"{mode} bound unit build failed: {directory / 'bound-unit-build.log'}")
        for name, expected in CASES.items():
            case_source = HERE / "cases" / (name + ".dpr")
            case_cmd = [*cmd[:-1], *(["-Fu" + str(directory)] if name == "BoundChangesStart" else []), str(case_source)]
            run = subprocess.run(case_cmd, cwd=directory, capture_output=True, text=True, timeout=120)
            (directory / f"{name}-build.log").write_text(run.stdout + run.stderr)
            if run.returncode:
                raise RuntimeError(f"{mode} {name} build failed: {directory / (name + '-build.log')}")
            case_exe = directory / (name + (".exe" if os.name == "nt" else ""))
            run = subprocess.run([str(case_exe)], cwd=directory, capture_output=True, text=True, timeout=30)
            (directory / f"{name}-run.log").write_text(run.stdout + run.stderr)
            if run.returncode or run.stdout != expected:
                raise RuntimeError(f"{mode} {name} changed loop semantics: {directory / (name + '-run.log')}")
        if mode == "O3":
            asm = (directory / "BoundChangesStart.s").read_text()
            marker = re.search(r"(?m)^P\$BOUNDCHANGESSTART_\$\$_CHECKCHANGES\$LONGINT:", asm)
            if not marker:
                raise RuntimeError("missing BoundChangesStart assembly")
            body = asm[marker.end():].split("\n.section ", 1)[0]
            if (not re.search(r"(?m)^\s*call\s+.*CHANGECALL", body) or
                    re.search(r"(?m)^\s*call\s+.*(?:CHANGEINLINE|CHANGEPPU)", body)):
                raise RuntimeError("O3 did not exercise call and inlined bound changes")
            asm = (directory / "seed_once.s").read_text()
            marker = re.search(r"(?m)^P\$SEED_ONCE_\$\$_ONEINDUCTION\$[^:]*:", asm)
            if not marker:
                raise RuntimeError("missing OneInduction assembly")
            body = asm[marker.end():].split("\n.section ", 1)[0]
            start = re.search(r"(?m)^\s*call\s+.*TAKESTART", body)
            end = re.search(r"(?m)^\s*call\s+.*ENDTHREE", body)
            if (not start or not end or start.end() >= end.start() or
                    not re.search(r"(?m)^\s*leaq\s+\([^\n]+,2\),", body[start.end():end.start()]) or
                    not re.search(r"(?m)^\s*addq\s+\$3,", body[end.end():]) or
                    re.search(r"\bimul", body)):
                raise RuntimeError("O3 lost the single-call strength-reduced loop")
            marker = re.search(r"(?m)^P\$SEED_ONCE_\$\$_CONTINUEINDUCTION\$[^:]*:", asm)
            if not marker:
                raise RuntimeError("missing ContinueInduction assembly")
            body = asm[marker.end():].split("\n.section ", 1)[0]
            if not re.search(r"(?m)^\s*addq\s+\$3,", body) or re.search(r"\bimul", body):
                raise RuntimeError("O3 lost strength reduction with Continue")
            asm = (directory / "FactorWeights.s").read_text()
            for name in ("HOT", "SCALAR", "MANY"):
                marker = re.search(rf"(?m)^P\$FACTORWEIGHTS_\$\$_{name}\$[^:]*:", asm)
                if not marker:
                    raise RuntimeError(f"missing FactorWeights.{name} assembly")
                body = asm[marker.end():].split("\n.section ", 1)[0]
                if re.search(r"\bimul", body):
                    raise RuntimeError(f"O3 recomputed FactorWeights.{name} products")
                if name == "SCALAR" and (".balign" not in body or
                        len(re.findall(r"(?m)^\s*(?:addq|leaq)\b",
                                       body.rsplit(".balign", 1)[-1])) > 3):
                    raise RuntimeError("O3 kept separate Scalar induction rows")
                if (name != "SCALAR" and (".balign" not in body or
                        "U_$P$FACTORWEIGHTS_$$_W" in body.rsplit(".balign", 1)[-1])):
                    raise RuntimeError(f"O3 reread FactorWeights.{name} weights in the loop")
            asm = (directory / "TrapOrderDistinct.s").read_text()
            marker = re.search(r"(?m)^P\$TRAPORDERDISTINCT_\$\$_SCORE\$[^:]*:", asm)
            if not marker:
                raise RuntimeError("missing TrapOrderDistinct.Score assembly")
            body = asm[marker.end():].split("\n.section ", 1)[0]
            if re.search(r"\bimul", body) or ".balign" not in body:
                raise RuntimeError("O3 did not factor the trapping-read test")
    (output / "identity.json").write_text(json.dumps({
        str(path): hashlib.sha256(path.read_bytes()).hexdigest()
        for path in (compiler, config, source, step_source, unit_source,
                     *(HERE / "cases" / (name + ".dpr") for name in CASES))
    }, indent=2))
    print(f"LOOP INDUCTION GATE: PASS O- O2 O3 O4; evidence {output}")


if __name__ == "__main__":
    main()
