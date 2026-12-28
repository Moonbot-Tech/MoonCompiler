"""Check that the two Mega cascades actually exercise an atomic on a spilled address."""

import os
import re
import subprocess
import sys
from pathlib import Path


def check(objdump, obj):
    def dump(*options):
        return subprocess.check_output([objdump, *options, obj], text=True, errors="replace",
                                       env={**os.environ, "LC_ALL": "C"})

    # Opening the large Win64 object dominates the check. Disassemble both
    # sections together, but verify each cascade against its own instructions.
    headers = dump("-h")
    targets = {}
    for name, opcode in (("cascadecompare", "cmpxchg"), ("cascadeadd", "xadd")):
        section = re.search(r"^\s*\d+\s+(\.text\S*\$\$_" + name + r"\$\S+)\s", headers, re.I | re.M)
        if not section:
            sys.exit(f"{obj}: missing Mega function {name}")
        targets[section[1]] = (name, opcode)
    options = [arg for section in targets for arg in ("-j", section)]
    listing = dump("-d", "-Mintel", "--no-show-raw-insn", *options)
    parts = re.split(r"^Disassembly of section (\S+):$", listing, flags=re.M)
    bodies = dict(zip(parts[1::2], parts[2::2]))
    for section, (name, opcode) in targets.items():
        body = bodies.get(section, "").lower()
        instructions = re.findall(r"^\s*[0-9a-f]+:\s+(.+)$", body, re.M)
        locked = [op for op in instructions if op.split()[0] == "lock"]
        for op in locked:
            if op.split()[1:2] != [opcode]:
                sys.exit(f"{name}: expected lock {opcode}, decoded {op}")
        if len(locked) != 20:
            sys.exit(f"{name}: expected 20 locked operations, found {len(locked)}")

        # Look for a reload of the address itself. Several operands may be
        # reloaded together, in any registers and at any offsets.
        restored = set()
        for op in instructions:
            if op.startswith("lock ") and any(re.search(r"\[" + reg + r"\b", op) for reg in restored):
                break
            reload = re.fullmatch(r"mov\s+(r\w+),qword ptr \[r[bs]p[^\]]*\]", op)
            if reload:
                restored.add(reload[1])
            else:
                restored.clear()
        else:
            sys.exit(f"{name}: no locked {opcode} used an address reloaded from the stack")


def check_darwin(executable: Path) -> None:
    # ARM64 emits helper calls. Inspect the linked image so BL relocations have names.
    listing = subprocess.check_output(["otool", "-tvV", executable], text=True, timeout=60)
    for routine, helper in (("CASCADECOMPARE", "cmp_xchg"), ("CASCADEADD", "add")):
        body = re.search(rf"^_.*?\$\$_{routine}\$[^\n]+:\n((?:[0-9a-f]+\t[^\n]*\n)+)", listing, re.M)
        calls = re.findall(r"\bbl\s+(fpc_atomic_\w+)", body[1]) if body else []
        if calls != [f"fpc_atomic_{helper}_32"] * 20:
            sys.exit(f"{routine}: expected 20 atomic {helper} calls, got {calls}")


if __name__ == "__main__":
    compiler, obj = map(Path, sys.argv[1:])
    if sys.platform == "darwin" and os.uname().machine == "arm64":
        check_darwin(obj.with_suffix(""))
        sys.exit(0)
    beside = compiler.resolve().with_name("objdump.exe")
    check(beside if beside.is_file() else "objdump", obj)
