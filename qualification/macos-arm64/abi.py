#!/usr/bin/env python3
"""Compare the installed Posix.* bindings with the macOS SDK selected by xcrun."""

from __future__ import annotations

import argparse
import difflib
import os
from pathlib import Path
import re
import subprocess


ROOT = Path(__file__).resolve().parents[2]
UNITS = ROOT / "packages/vcl-compat/src/darwin"
CONTRACT = ROOT / "qualification/suite/tests/rtl-api/rtl_api_posix_contracts.dpr"
HEADERS = (
    "stdio.h stdint.h stddef.h sys/types.h sys/stat.h sys/time.h sys/mman.h sys/socket.h sys/poll.h "
    "time.h errno.h unistd.h fcntl.h dlfcn.h netinet/in.h arpa/inet.h netdb.h pthread.h signal.h"
).split()
SCALARS = (
    "size_t ssize_t off_t pid_t uid_t gid_t mode_t dev_t ino_t nlink_t time_t clock_t clockid_t "
    "socklen_t nfds_t sigset_t"
).split()
OPAQUE = "pthread_t pthread_attr_t pthread_mutex_t pthread_cond_t pthread_mutexattr_t pthread_condattr_t".split()
FIELDS = {
    "struct stat": (
        "st_dev st_mode st_nlink st_ino st_uid st_gid st_rdev st_atimespec st_mtimespec st_ctimespec "
        "st_birthtimespec st_size st_blocks st_blksize st_flags st_gen st_lspare st_qspare"
    ),
    "struct tm": "tm_sec tm_min tm_hour tm_mday tm_mon tm_year tm_wday tm_yday tm_isdst tm_gmtoff tm_zone",
    "struct timespec": "tv_sec tv_nsec",
    "struct timeval": "tv_sec tv_usec",
    "struct timezone": "tz_minuteswest tz_dsttime",
    "struct sigaction": "sa_handler sa_mask sa_flags",
    "struct pollfd": "fd events revents",
    "struct addrinfo": "ai_flags ai_family ai_socktype ai_protocol ai_addrlen ai_canonname ai_addr ai_next",
    "struct sockaddr": "sa_len sa_family sa_data",
    "struct sockaddr_storage": "ss_len ss_family",
    "struct linger": "l_onoff l_linger",
    "struct in_addr": "s_addr",
    "struct in6_addr": "s6_addr",
    "struct sockaddr_in": "sin_len sin_family sin_port sin_addr sin_zero",
    "struct sockaddr_in6": "sin6_len sin6_family sin6_port sin6_flowinfo sin6_addr sin6_scope_id",
}


def rtl_imports(sdk: Path) -> set[str]:
    names = set()
    for profile in ("lib/fpc", "ide/fpc"):
        folder, = (sdk / profile).glob("*/units/aarch64-darwin")
        objects = sorted(folder.glob("rtl*/*.o"))

        def symbols(option):
            lines = subprocess.check_output(["xcrun", "nm", option, *objects], text=True, timeout=30)
            return {s[1:] for s in lines.splitlines() if s.startswith("_") and not s.endswith(":")}

        # Resolve unit-to-unit imports first. Startup supplies these two symbols in the executable.
        found = symbols("-uj") - symbols("-gUj") - {"PASCALMAIN", "_stklen"}
        # Interface-only imports have no relocation until a client calls them.
        for unit, required in (("dl", {"dlopen", "dlclose", "dlsym", "dlerror"}),
                               ("baseunix", {"sleep", "sigpending", "sigsuspend"})):
            declared = subprocess.check_output(
                [sdk / "bin/ppudump", "-VI", folder / f"rtl/{unit}.ppu"], text=True, timeout=30)
            imports = re.findall(r"^\s+(\S+) as (\S+)\(OrdNr:", declared, re.M)
            bindings = {name for name, symbol in imports if symbol == "_" + name}
            if not required <= bindings or len(bindings) != len(set(imports)):
                raise SystemExit(f"Invalid Darwin import spelling in {profile}/{unit}")
            found.update(bindings)
        if len(found) < 170:
            raise SystemExit(f"Unexpected RTL inventory for {profile}: {len(found)}")
        names.update(found)
    return names


def generate(out: Path, imports: set[str]) -> tuple[int, set[str]]:
    units = sorted(UNITS.glob("posix.*.pp"))
    if len(units) != 17:
        raise SystemExit(f"expected 17 Darwin Posix units, found {len(units)}")
    c = [f"#include <{header}>" for header in HEADERS] + ["int main(void) {"]
    pas = ["program ABI;", "{$mode delphi}{$packrecords c}", "uses ctypes," + ",".join(p.stem for p in units) + ";", "var"]
    body = ["begin"]

    def compare(label: str, native: str, pascal: str) -> None:
        c.append(rf'  printf("{label}=%lld\n", (long long)({native}));')
        body.append(f"  WriteLn('{label}=',Int64({pascal}));")

    aliases = {"struct stat": "_stat", "struct sigaction": "sigaction_t"}
    for index, native in enumerate([*SCALARS, *OPAQUE, *FIELDS]):
        name = aliases.get(native, native.split()[-1])
        var = f"v{index}"
        # Padding after a single byte exposes the compiler's natural alignment.
        pas.append(f"  {var}: record pad: Byte; x: {name}; end;")
        compare(f"size.{name}", f"sizeof({native})", f"SizeOf({name})")
        compare(f"align.{name}", f"_Alignof({native})", f"PtrUInt(@{var}.x) - PtrUInt(@{var})")
        if native in SCALARS:
            compare(f"signed.{name}", f"(({native})-1)<({native})0", f"Ord(Low({name})<0)")
        for field in FIELDS.get(native, "").split():
            address = "@@" if field == "sa_handler" else "@"
            offset = f"PtrUInt({address}{var}.x.{field}) - PtrUInt(@{var}.x)"
            compare(f"offset.{name}.{field}", f"offsetof({native}, {field})", offset)
            compare(f"width.{name}.{field}", f"sizeof((({native}*)0)->{field})", f"SizeOf({var}.x.{field})")

    constants = 0
    symbols = set()
    for unit in units:
        interface = unit.read_text().split("implementation")[0]
        for name in re.findall(r"^  ([A-Z][A-Z0-9_]+) = ", interface, re.M):
            compare(f"constant.{name}", f"(intptr_t){name}", f"PtrInt({unit.stem}.{name})")
            constants += 1
        for name, alias in re.findall(r"^(?:function|procedure) (\w+)[^\n]*external 'c'(?: name '(\w+)')?;",
                                      interface, re.M):
            symbols.add(alias or name)
    for symbol in sorted(symbols | imports):
        c.append(f'  if (!dlsym(RTLD_DEFAULT,"{symbol}")) puts("missing: {symbol}");')
    if constants < 145 or len(symbols) < 120:
        raise SystemExit(f"binding inventory shrank to {constants} constants and {len(symbols)} exports")
    (out / "abi.c").write_text("\n".join([*c, "  return 0;", "}", ""]))
    (out / "abi.pp").write_text("\n".join([*pas, *body, "end.", ""]))
    return constants, symbols


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sdk", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    sdk = args.sdk.resolve(strict=True)
    out = args.out.resolve()
    out.mkdir(parents=True)

    def run(command, log):
        with (out / log).open("wb") as stream:
            result = subprocess.run(command, cwd=out, stdout=stream, stderr=subprocess.STDOUT,
                                    env=dict(os.environ, TMPDIR=str(out)), timeout=60)
        data = (out / log).read_text(errors="replace")
        if result.returncode:
            raise SystemExit(f"{log} failed with exit {result.returncode}\n{data[-1600:]}")
        return data

    imports = rtl_imports(sdk)
    constants, symbols = generate(out, imports)
    run(["xcrun", "--sdk", "macosx", "clang", "-std=c11", "-Wall", "-Wextra", "-Werror",
         "abi.c", "-Wl,-needed-liconv", "-o", "native"], "clang.log")
    expected = run([out / "native"], "clang.txt")
    fpc = [sdk / "bin/fpc", "-n", f"@{sdk}/etc/moon-base.cfg", f"-FU{out}", f"-FE{out}"]
    run([*fpc, "-O2", "abi.pp"], "pascal.log")
    actual = run([out / "abi"], "pascal.txt")
    if expected != actual:
        diff = difflib.unified_diff(expected.splitlines(True), actual.splitlines(True), "clang", "Pascal", n=0)
        raise SystemExit("".join(diff))
    print(f"ABI_MATCH {len(expected.splitlines())} comparisons, {constants} constants, "
          f"{len(symbols)} Posix and {len(imports)} RTL C exports")
    extra = Path(__file__).with_name("DarwinPosixCalls.dpr")
    for opt in ("-O-", "-O2", "-O3"):
        hits = set()
        for test, marker in [(CONTRACT, "RTL_API_POSIX_CONTRACTS_OK"), (extra, "POSIX_EXTRA_PASS")]:
            tag = test.stem + opt
            run([*fpc, opt, test], tag + ".compile")
            obj = out / (test.stem + ".o")
            nm = run(["xcrun", "nm", "-ju", obj], tag + ".nm")
            hits.update(s[1:] for s in nm.splitlines() if s.startswith("_"))
            link = out / "link"
            link.symlink_to(".")
            try:
                result = run([out / test.stem], tag + ".run")
            finally:
                link.unlink()
            if marker not in result or (test == extra and "POSIX_MARK" not in result):
                raise SystemExit(f"{tag} unexpected output {result!r}")
        if symbols - hits:
            raise SystemExit(f"{opt} missing direct imports: {sorted(symbols-hits)}")
        print(opt, "POSIX_CALLS_PASS", len(symbols))


if __name__ == "__main__":
    main()
