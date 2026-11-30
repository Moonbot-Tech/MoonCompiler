"""Compare two product MM objects built with the same x86-64 compiler and -CX."""
import argparse
from pathlib import Path
import re
import subprocess


def dump(tool, obj, *args):
    return subprocess.check_output([tool, *args, str(obj)], text=True)


def sections(tool, obj):
    listing = dump(tool, obj, "-drwz")
    # FPC numbers the Win64 finally handler of the fragmentation scanner
    # by declaration order. Keep its code, relocation and owner in the comparison.
    listing = re.sub(r"(currentheapfragmentationstatus\$\$tmmfragmentationstatus_\$\$_fin\$)[\da-f]{8}\b",
                     r"\g<1>local", listing, flags=re.I)
    result = {}
    for name, body in re.findall(r"^Disassembly of section (.*?):\n(.*?)(?=^Disassembly of section |\Z)", listing, re.M | re.S):
        if name in result:
            raise ValueError(f"ambiguous section {name}")
        result[name] = body.strip()
    return result


def manager_table(tool, obj):
    headers = dump(tool, obj, "-h")
    name, = re.findall(r"^\s*\d+\s+(\S+\$\$_NEWMM)\s", headers, re.I | re.M)
    data = dump(tool, obj, "-rs", "-j", name)
    return data.split("file format ", 1)[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reference", type=Path)
    parser.add_argument("candidate", type=Path)
    parser.add_argument("--objdump", default="objdump")
    args = parser.parse_args()
    old = sections(args.objdump, args.reference)
    new = sections(args.objdump, args.candidate)
    cold = {"tryallocmediumprefetch", "samplemediumstandby", "scanmediumfragmentation", "currentheapfragmentationstatus",
            "initializememorymanager", "freemediumpool"}
    expected = {"_getmem", "_allocmem", "_freemem", "_freememsize", "_reallocmem", "_memsize"} | cold
    names = {section: section.split("_$$_")[-1].split("$")[0] for section in old}
    for section in old:
        if section.endswith("currentheapfragmentationstatus$$tmmfragmentationstatus_$$_fin$local"):
            names[section] = "currentheapfragmentationstatus"
    if expected - set(names.values()):
        raise SystemExit("Missing product MM code sections, use the same -CX build for both objects")
    if manager_table(args.objdump, args.reference) != manager_table(args.objdump, args.candidate):
        raise SystemExit("The installed memory-manager callbacks or table bytes changed")
    changed = [section for section in old if old[section] != new.get(section)]
    for section in changed:
        print("changed:", section)
    if any(names[section] not in cold or section not in new for section in changed):
        raise SystemExit("An original procedure outside the reviewed cold paths changed")
    print(f"PASS: {len(old) - len(changed)}/{len(old)} original code sections identical, including relocations; same MM callbacks")


if __name__ == "__main__":
    main()
