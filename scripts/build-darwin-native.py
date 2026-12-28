#!/usr/bin/env python3
"""Build the pinned native dependencies with Xcode for macOS on Apple silicon."""
import hashlib
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
target = "aarch64-darwin"
common = ["clang", "-arch", "arm64", "-mmacosx-version-min=11.0", "-O2", "-DNDEBUG",
          "-fvisibility=hidden", "-fPIC", "-fno-builtin", "-fno-stack-protector",
          "-fasynchronous-unwind-tables", "-U_FORTIFY_SOURCE", "-D_FORTIFY_SOURCE=0"]
callbacks = {"malloc", "free", "memcpy", "memmove", "memset", "memcmp", "strlen", "strchr"}


def symbols(objects):
    defined, external = set(), set()
    for line in subprocess.check_output(["nm", "-gP", *objects], text=True).splitlines():
        fields = line.split()
        if len(fields) >= 2 and fields[0].startswith("_"):
            (external if fields[1] == "U" else defined).add(fields[0][1:])
    return defined, external - defined


def build(archive, digest, library):
    if hashlib.sha256(archive.read_bytes()).hexdigest() != digest:
        raise SystemExit(f"Unexpected source checksum: {archive}")
    with tempfile.TemporaryDirectory() as work:
        subprocess.run(["tar", "xzf", archive, "-C", work], check=True)
        src = Path(work) / archive.name.removesuffix(".tar.gz")
        out = archive.parent / target
        out.mkdir(exist_ok=True)
        flags = common.copy()
        if library == "zlib":
            files = [src / (name + ".c") for name in "adler32 crc32 deflate inffast inflate inftrees trees zutil".split()]
            flags += ["-DHAVE_HIDDEN", "-DLIT_MEM"]
        elif library == "brotli":
            files = sorted([*(src / "c/common").glob("*.c"), *(src / "c/dec").glob("*.c")])
            flags += ["-DBROTLI_STATIC", "-ffreestanding", "-I" + str(src / "c/include")]
        else:
            src = src / "src"
            for name in ("config.h", "pcre2.h"):
                shutil.copy(src / (name + ".generic"), src / name)
            shutil.copy(src / "pcre2_chartables.c.dist", src / "pcre2_chartables.c")
            sources = (src.parent / "Makefile.am").read_text().split("COMMON_SOURCES =")[1].split("\n\n", 1)[0]
            files = [src / "pcre2_chartables.c"] + [src / name for name in re.findall(r"src/(\w+\.c)\b", sources)]
            flags += ["-DHAVE_CONFIG_H", "-DSUPPORT_PCRE2_16", "-DSUPPORT_UNICODE", "-DSUPPORT_JIT",
                      "-DPCRE2_CODE_UNIT_WIDTH=16", "-DPCRE2_STATIC", "-I" + str(src.parent / "deps/sljit/sljit_src")]

        def compile_objects(defines):
            for file, obj in zip(files, objects):
                subprocess.run([*flags, *defines, "-c", file, "-o", obj], check=True)

        objects = [Path(work) / ((file.parent.name + "_" if library == "brotli" else "") + file.stem + ".o") for file in files]
        # Mach-O prefixes C symbols with an underscore. Namespace the C identifiers before assembly.
        compile_objects([])
        names, imports = symbols(objects)
        prefix = "moon_" + library + "_"
        if library != "zlib":
            names.update(imports & callbacks)
        compile_objects([f"-D{name}={prefix}{name}" for name in sorted(names)])
        defined, imports = symbols(objects)
        if not defined or any(not name.startswith(prefix) for name in defined):
            raise SystemExit(f"Unexpected {library} symbols: {defined}")
        if library != "zlib" and imports & callbacks:
            raise SystemExit(f"Unprefixed {library} callbacks: {sorted(imports & callbacks)}")
        if library == "pcre":
            subprocess.run(["libtool", "-static", "-D", "-o", out / "libmoonpcre2.a", *objects], check=True)
        else:
            for obj in objects:
                shutil.copy(obj, out / ("moon" + library + "_" + obj.name))
        print(library, len(objects), "objects; imports", sorted(imports), flush=True)


build(root / "rtl/inc/zlib/zlib-1.3.1.tar.gz", "9a93b2b7dfdac77ceba5a558a580e74667dd6fede4585b91eefb60f03b72df23", "zlib")
build(root / "packages/vcl-compat/native/brotli/brotli-1.2.0.tar.gz", "816c96e8e8f193b40151dad7e8ff37b1221d019dbcb9c35cd3fadbfe6477dfec", "brotli")
build(root / "packages/libpcre/native/pcre2-10.49.tar.gz", "929f0b20e62879252a15886b06c89f1edef61a363cbd5826fb041080a5e557ae", "pcre")
