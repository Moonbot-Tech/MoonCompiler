#!/usr/bin/env python3
"""Verify the actual AArch64 ownership loads in the shipped System object."""
import re
import subprocess
import sys
from pathlib import Path

EXPECTED = {
    "ANSISTR_DECR_REF": "w", "ANSISTR_FINALIZE_MANY": "w", "ANSISTR_ASSIGN": "w",
    "ANSISTR_UNIQUE": "w", "ANSISTR_SETLENGTH": "w", "ANSISTR_CONCAT": "w",
    "ANSISTR_CONCAT_MULTI": "w", "ANSISTR_COPY": "w", "SETCODEPAGE": "w",
    "UNICODESTR_DECR_REF": "w", "UNICODESTR_FINALIZE_MANY": "w", "UNICODESTR_UNIQUE": "w",
    "UNICODESTR_SETLENGTH": "w", "UNICODESTR_CONCAT": "w", "UNICODESTR_CONCAT_MULTI": "w",
    "UNICODESTR_COPY": "w", "TINTERFACEDOBJECT_$__$$__RELEASE": "w",
    "TINTERFACEDOBJECT_$__$$_AFTERCONSTRUCTION": "w",
    "DYNARRAY_CLEAR": "x", "DYNARRAY_ASSIGN": "x", "DYNARRAY_SETLENGTH": "x",
    "DYNARRAY_SETLENGTH_RECORD": "xx", "DYNARRAY_SETLENGTH_WEAK": "xx",
    "DYNARRAY_DELETE": "x", "DYNARRAY_DELETE_WEAK": "x", "ARRAY_TO_DYNARRAY_COPY_UNMANAGED": "x",
    "DYNARRAY_INSERT": "xxx", "DYNARRAY_CONCAT": "xx", "DYNARRAY_CONCAT_MULTI": "xx",
}


def main():
    obj = Path(sys.argv[1])
    text = subprocess.check_output(["otool", "-tvV", obj], text=True)
    loads = {}
    name = None
    for line in text.splitlines():
        if line.endswith(":"):
            # otool selects either the public alias or the Pascal symbol at
            # the same address. Compare the complete canonical suffix.
            name = line[:-1].upper().replace('DYNARR_', 'DYNARRAY_').replace(
                'ARR_TO_DYNARRAY_', 'ARRAY_TO_DYNARRAY_')
            continue
        match = re.search(r"\bldar\s+([wx])\d+,", line)
        if match and name:
            loads[name] = loads.get(name, "") + match.group(1)
    failed = []
    for suffix, required in EXPECTED.items():
        pattern = r"(?:^|[_$])" + re.escape(suffix) + r"(?:$|\$)"
        if not any(re.search(pattern, name) and required in value for name, value in loads.items()):
            failed.append(suffix)
    if failed:
        raise SystemExit("Missing LDAR in " + ", ".join(failed))
    print("ARM64_OWNERSHIP_LOADS_PASS", len(EXPECTED), "routines")


if __name__ == "__main__":
    main()
