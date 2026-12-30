#!/usr/bin/env python3
"""Preserve conditional memory writes while keeping private Min/Max fast paths."""

import argparse
import os
from pathlib import Path
import re
import subprocess


SOURCE = Path(__file__).with_name("conditional_store.pas")


def run(command, directory, label):
    result = subprocess.run(command, cwd=directory, capture_output=True, text=True, timeout=120)
    (directory / f"{label}.log").write_text(result.stdout + result.stderr, encoding="utf-8")
    if result.returncode:
        raise RuntimeError(f"{label} exited {result.returncode}; see {directory / (label + '.log')}")
    return result.stdout


def body(asm, name):
    match = re.search(rf"^P\$CONDITIONAL_STORE_\$\$_{name}\$[^:]+:$", asm, re.M)
    if match is None:
        raise RuntimeError(f"missing {name} in assembly")
    return asm[match.end():asm.index("\tret", match.end())]


def check_updates(asm, level, prefix=""):
    for name, suffix in (("UPDATEDOUBLE", "sd"), ("UPDATESINGLE", "ss")):
        code = body(asm, name)
        for op in ("min", "max"):
            if not re.search(rf"\t{prefix}{op}{suffix}\s+[^,\n]*\(", code):
                raise RuntimeError(f"{level}: {name} did not fold the {op} load")
        if re.search(rf"\t{prefix}mov{suffix}\s+[^,\n]*\(", code):
            raise RuntimeError(f"{level}: {name} retained a separate load")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compiler", type=Path, required=True)
    parser.add_argument("--config", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    compiler = args.compiler.resolve()
    config = args.config.resolve()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    modes = {level: ["-" + level] for level in ("O-", "O2", "O3", "O4")}
    modes["store"] = ["-O3", "-OoMINMAXSTORE", "-dEXPECT_MINMAXSTORE"]
    modes["reset"] = ["-O3", "-OoMINMAXSTORE", "-OoNOMINMAXSTORE"]
    for level, flags in modes.items():
        directory = output / level
        directory.mkdir()
        command = [str(compiler), "-n", "@" + str(config), *flags,
                   "-FU" + str(directory), "-FE" + str(directory), str(SOURCE)]
        run(command, directory, "compile")
        executable = directory / (SOURCE.stem + (".exe" if os.name == "nt" else ""))
        if run([str(executable)], directory, "run").strip() != "COND_MINMAX_PASS":
            raise RuntimeError(f"{level}: wrong result")
        if level != "O-":
            run([*command[:-1], "-al", str(SOURCE)], directory, "compile-asm")
            asm = (directory / (SOURCE.stem + ".s")).read_text()
            check_updates(asm, level)
            float_max = body(asm, "MAYBESETFLOATMAX")
            if level == "store":
                for name in ("MAYBESETINT", "ARRAYARG"):
                    if not re.search(r"\tcmov\w+q", body(asm, name)):
                        raise RuntimeError(f"{name}: missing opt-in CMOV")
                mixed = body(asm, "MIXED")
                if "\tmaxsd" not in float_max or "\tmaxsd" not in mixed or "\tminsd" in mixed or "\tcall" in mixed:
                    raise RuntimeError("wrong Min/Max permission after inline or POP")
            elif re.search(r"\tjp\s+", float_max) or not re.search(r"\tj(?:be|na)\s+", float_max):
                raise RuntimeError(f"{level}: float max retained redundant parity branch")
            for name in ("LOCAL", "LOCALARRAY", "LOCALRECORD", "EXPLICITBOTH"):
                if not re.search(r"\tcmov\w+q", body(asm, name)):
                    raise RuntimeError(f"{level}: {name} lost its CMOV")
    # Check the AVX encoding without requiring AVX on the host.
    directory = output / "avx"
    directory.mkdir()
    run([str(compiler), "-n", "@" + str(config), "-O3", "-CfAVX", "-al",
         "-FU" + str(directory), "-FE" + str(directory), str(SOURCE)], directory, "compile")
    check_updates((directory / (SOURCE.stem + ".s")).read_text(), "avx", "v")
    print("COND_MINMAX_PASS O- O2 O3 O4 MINMAXSTORE NOMINMAXSTORE")


if __name__ == "__main__":
    main()
