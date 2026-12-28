#!/usr/bin/env python3
"""Run the pinned Apple Silicon MM and a private copy with forced mmap failures."""
import argparse
import hashlib
import subprocess
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
MEMORY = ROOT / "qualification/suite/tests/memory"
UNIT = "mormot.core.fpcx64mm"
FLAGS = ["-dFPCMM_REPORTMEMORYLEAKS", "-dFPCMM_SMALLLASTFREE_TEST",
         "-dFPCMM_MEDIUMLASTFREE_TEST", "-dFPCMM_SMALLPOOL_REUSE_TEST"]
DIAG = "-dFPCX64MM_DIAGNOSTIC"


def run(work, *args, code=0):
    proc = subprocess.run(args, cwd=work, text=True, stderr=subprocess.STDOUT,
                          stdout=subprocess.PIPE, timeout=180)
    if proc.returncode != code:
        raise SystemExit(f"{args} returned {proc.returncode}, expected {code}\n{proc.stdout}")
    return proc.stdout


def build(work, fpc, source, *flags):
    run(work, fpc, "-B", "-vew", "-dRELEASE", "-O3", "-FU.", "-FE.",
        *FLAGS, *flags, source)
    return work / source.stem


def check(work, exe, marker, *args):
    log = run(work, exe, *args)
    if (marker not in log or log.count("FPCMM_REPORTMEMORYLEAKS_BEGIN") != 1
            or log.count("FPCMM_REPORTMEMORYLEAKS_DONE") != 1
            or "LEAKS MEMORY" in log or "first-violation" in log
            or ("live-blocks=" in log and "live-blocks=0 " not in log)):
        raise SystemExit(f"{exe.name} bad result\n{log}")
    print(exe.name, *args, marker, "clean", flush=True)
    return log


def inject(work, mm):
    # Keep the unmodified pinned unit in the product runs. Only the private
    # unit under vanilla runtime gets an OS failure and discard observer.
    text = mm.read_text(encoding="utf-8-sig")
    hooks = {
        f"unit {UNIT};": "unit darwin_private_mm;",
        "\ninterface\n": """
interface
var
  MapFailures, DiscardResult: longint;
  WatchedAddress: PtrUInt;
""",
        "function OsMap(Size: PtrUInt): pointer;": """
function TryMap(Size: PtrUInt): pointer;
begin
  if MapFailures > 0 then
  begin
    dec(MapFailures);
    exit(pointer(-1));
  end;
  result := mmap(nil, Size, PROT_READ_WRITE, MAP_PRIVATE or MAP_ANON, -1, 0);
end;

function OsMap(Size: PtrUInt): pointer;""",
        "  madvise(pointer(First), Limit - First, MADV_FREE);": """
  if madvise(pointer(First), Limit - First, MADV_FREE) <> 0 then
    InterlockedExchange(DiscardResult, -1)
  else if (WatchedAddress >= First) and (WatchedAddress < Limit) then
    InterlockedExchange(DiscardResult, 1);""",
    }
    call = "mmap(nil, Size, PROT_READ_WRITE, MAP_PRIVATE or MAP_ANON, -1, 0)"
    if text.count(call) != 2:
        raise SystemExit("mmap test sites changed")
    text = text.replace(call, "TryMap(Size)")
    for old, new in hooks.items():
        if text.count(old) != 1:
            raise SystemExit(f"MM hook site changed: {old}")
        text = text.replace(old, new)
    (work / "darwin_private_mm.pas").write_text(text)
    (work / "mm_late_reference.pas").write_text("""unit mm_late_reference;
interface
var LateValue: UnicodeString;
implementation
finalization
  if (Length(LateValue) <> 2048) or (LateValue[2048] <> 'Z') then Halt(2);
  LateValue := '';
  Writeln('LATE_FINALIZER_PASS');
end.
""")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("fpc", type=Path, help="native SDK bin/fpc")
    parser.add_argument("--full", action="store_true", help="include memory_mega full")
    options = parser.parse_args()
    fpc = options.fpc.absolute()
    source = ROOT / "runtime/mm/aarch64-darwin" / (UNIT + ".pas")
    installed = fpc.parent.parent / "runtime/mm"
    candidates = (installed / source.name, installed / "aarch64-darwin" / source.name)
    if not any(p.is_file() and p.read_text() == source.read_text() for p in candidates):
        raise SystemExit("SDK MM source differs from the Darwin unit")
    print("mm", hashlib.sha256(source.read_bytes()).hexdigest(), flush=True)
    with tempfile.TemporaryDirectory(prefix="darwin-mm-") as tmp:
        work = Path(tmp)
        for opt in ("-O-", "-O2", "-O3"):
            for flags in ((), (DIAG,)):
                print(opt, *flags, flush=True)
                exe = build(work, fpc, HERE / "darwin_arm64_contract.dpr", opt, *flags)
                log = check(work, exe, "DARWIN_ARM64_MM_PASS")
                if flags and "FPCX64MM_DIAGNOSTIC live-blocks=0 " not in log:
                    raise SystemExit(f"diagnostic shutdown missing\n{log}")
        asm = run(work, "otool", "-tvV", work / (UNIT + ".o"))
        for op in ("casab\tw1, w2, [x0]", "casab\tw4, w5, [x3]", "casab\tw3, w4, [x2]",
                   "stlrb\twzr, [x3]", "stlrb\twzr, [x2]", "TPIDRRO_EL0"):
            if op not in asm:
                raise SystemExit(f"missing {op} in {exe}")
        for path, marker in (
            (HERE / "ownership_visibility.dpr", "OWNERSHIP_VISIBILITY_PASS"),
            (HERE / "memory_oom_contract.dpr", "MEMORY_OOM_CONTRACT_PASS"),
            (HERE / "medium_arenas.dpr", "PASS owners="),
            (MEMORY / "memory_status.dpr", "MEMORY_STATUS_PASS"),
            (MEMORY / "memory_hot_small_pool.dpr", "MEMORY_HOT_SMALL_POOL_PASS"),
            (MEMORY / "memory_large_boundary.dpr", "MEMORY_LARGE_BOUNDARY_PASS"),
            (MEMORY / "memory_small_pool_last_free_finalize.dpr", "SMALL_POOL_LAST_FREE_REPORT_PENDING"),
            (ROOT / "RTL-test/semantic/mm_hotpath_stress_semantic.dpr", "MM_HOTPATH_STRESS_PASS"),
        ):
            check(work, build(work, fpc, path), marker)
        check(work, build(work, fpc, HERE / 'memory_oom_contract.dpr', DIAG), 'MEMORY_OOM_CONTRACT_PASS')
        check(work, build(work, fpc, HERE / 'MediumQueue.dpr', DIAG), 'MEDIUM_QUEUE_PASS')
        for name, marker, faults in (
            ("memory_mm_diagnostic", "MEMORY_MM_DIAGNOSTIC_PASS", "d s f o g q m w"),
            ("memory_deferred_small_pool_diagnostic", "DEFERRED_SMALL_POOL_DIAGNOSTIC_PASS",
             "owner header size nonempty chain interior cycle"),
        ):
            exe = build(work, fpc, MEMORY / (name + ".dpr"), DIAG)
            check(work, exe, marker, "healthy")
            for mode in faults.split():
                log = run(work, exe, mode, code=218)
                if log.count("FPCX64MM_DIAGNOSTIC first-violation ") != 1:
                    raise SystemExit(f"missing diagnostic for {mode}\n{log}")
            print(name, "detected", faults, flush=True)
            if name == "memory_mm_diagnostic":
                log = run(work, exe, "leak")
                if not all(x in log for x in ("diagnostic-leak", "small block leak",
                                              "FPCMM_REPORTMEMORYLEAKS_DONE")):
                    raise SystemExit(f"missing deliberate leak\n{log}")
            else:
                check(work, exe, "COMPACT_DEFERRED_POOL_PASS", "compact")
        exe = build(work, fpc, HERE / "compact_contract.dpr")
        check(work, exe, "COMPACT_INACTIVE_PASS", "off")
        check(work, exe, "COMPACT_CONTRACT_PASS")
        inject(work, source)
        exe = build(work, fpc, HERE / "darwin_arm64_injected.dpr",
                    "-dMOONCOMPILER_VANILLA_RUNTIME", "-Fu.")
        log = check(work, exe, "DARWIN_ARM64_INJECTED_PASS")
        if not (0 <= log.find("LATE_FINALIZER_PASS") < log.find("FPCMM_REPORTMEMORYLEAKS_BEGIN")):
            raise SystemExit(f"incorrect shutdown order\n{log}")
        no_runtime = work / "oom203.dpr"
        no_runtime.write_text("""program oom203;
uses darwin_private_mm;
begin
  ReturnNilIfGrowHeapFails := false;
  GetMem(High(PtrUInt));
  Halt(1);
end.
""")
        exe = build(work, fpc, no_runtime, "-dMOONCOMPILER_VANILLA_RUNTIME")
        if "Runtime error 203" not in run(work, exe, code=203):
            raise SystemExit("missing runtime error 203")
        if options.full:
            check(work, build(work, fpc, MEMORY / "memory_mega.dpr"), "MEMORY_MEGA_PASS", "full")
    print("DARWIN_ARM64_MM_GATE_PASS")


if __name__ == "__main__":
    main()
