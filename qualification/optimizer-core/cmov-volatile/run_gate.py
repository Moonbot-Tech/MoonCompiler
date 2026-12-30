#!/usr/bin/env python3
"""Keep conditional volatile loads conditional while retaining ordinary CMOV."""

import argparse
import os
from pathlib import Path
import re
import subprocess


SOURCE = Path(__file__).with_name("conditional_volatile.pas")
ADDRESS_SOURCE = Path(__file__).with_name("changed_address.pas")
HEAD = re.compile(r"^P\$CONDITIONAL_VOLATILE_\$\$_(VOLREAD|PLAINREAD|VOLLOCAL|PLAINLOCAL)\$BOOLEAN(?:\$QWORD)?\$\$QWORD:$", re.M)


def body(asm, name):
    match = next((m for m in HEAD.finditer(asm) if m.group(1) == name), None)
    if match is None:
        raise RuntimeError(f"missing {name} in assembly")
    return asm[match.end():asm.index("\tret", match.end())]


def run(command, cwd):
    result = subprocess.run(command, cwd=cwd, capture_output=True, text=True, timeout=120)
    if result.returncode:
        raise RuntimeError(f"{command[0]} failed: {result.stdout}{result.stderr}")
    return result.stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compiler", type=Path, required=True)
    parser.add_argument("--config", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    for level in ("O2", "O3"):
        directory = out / level
        directory.mkdir()
        run([str(args.compiler.resolve()), "-n", "@" + str(args.config.resolve()),
             "-" + level, "-al", "-FU" + str(directory), "-FE" + str(directory), str(SOURCE)], directory)
        exe = directory / (SOURCE.stem + (".exe" if os.name == "nt" else ""))
        if run([str(exe)], directory).strip() != "7 1234567890123 7 1234567890123 7 1234567890123 7 1234567890123":
            raise RuntimeError(f"{level}: wrong values")
        asm = (directory / (SOURCE.stem + ".s")).read_text()
        volatile = body(asm, "VOLREAD" if os.name == "nt" else "VOLLOCAL")
        plain = body(asm, "PLAINREAD" if os.name == "nt" else "PLAINLOCAL")
        guarded_load = r"\tj\w+\s+\.L\w+\s*\n\tmovq\s+"
        guarded_load += (r"(U_\$P\$CONDITIONAL_VOLATILE_\$\$_G\(%rip\))"
                         if os.name == "nt" else r"(-?\d*\(%r(?:sp|bp)\))")
        guarded_load += r",%rax"
        match = re.search(guarded_load, volatile)
        if match is None:
            raise RuntimeError(f"{level}: volatile read is not guarded by a branch")
        reads = re.findall(
            r"^\t[a-z]\w*\s+" + re.escape(match.group(1)) + r"(?:,|\s*$)", volatile, re.M)
        if len(reads) != 1:
            raise RuntimeError(f"{level}: volatile source was read {len(reads)} times")
        plain_cmov = (r"\tcmov\w+q\s+U_\$P\$CONDITIONAL_VOLATILE_\$\$_G"
                      if os.name == "nt" else r"\tcmov\w+q\s+-?\d*\(%r(?:sp|bp)\),%rax")
        if not re.search(plain_cmov, plain):
            raise RuntimeError(f"{level}: ordinary read lost its CMOV")
        run([str(args.compiler.resolve()), "-n", "@" + str(args.config.resolve()),
             "-" + level, "-al", "-FU" + str(directory), "-FE" + str(directory), str(ADDRESS_SOURCE)], directory)
        address_exe = directory / (ADDRESS_SOURCE.stem + (".exe" if os.name == "nt" else ""))
        if run([str(address_exe)], directory).strip() != "CMOV_ADDRESS_PASS":
            raise RuntimeError(f"{level}: conditional memory read used a changed address")
        address_asm = (directory / "changed_address.s").read_text()
        stable = address_asm.split("P$CHANGED_ADDRESS_$$_STABLEARM$PINT64$QWORD$$QWORD:", 1)[1].split("\tret", 1)[0]
        if len(re.findall(r"\tcmov\w+q", stable)) != 2:
            raise RuntimeError(f"{level}: stable-address double-arm CMOV was lost")
    print("CMOV_VOLATILE_GATE_PASS O2 O3: volatile guard, changed-address guard, stable CMOV, values")


if __name__ == "__main__":
    main()
