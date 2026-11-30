"""Run the production Linux x86-64 compact allocator on a captured warm heap."""
import argparse
import bisect
import gzip
import hashlib
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import sys
import tempfile
import threading


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
MM = ROOT / "runtime/mm/mormot.core.fpcx64mm.pas"
POOL_BYTES = 1310720
CASE_SHA256 = "5e84573cedee82acf4002640881211f456de4b1727cd545f749340d55a7e9ffa"


def build(compiler, config, mm, temp):
    source = mm.read_text(encoding="utf-8-sig")
    decl = "function CurrentHeapFragmentationStatus: TMMFragmentationStatus;"
    assert source.count(decl) == 2
    source = source.replace(decl, "procedure SeedCapturedHeap;\nprocedure CheckCapturedPayload;\n"
                            "procedure SampleCapturedHeap(const phase: shortstring);\n" + decl, 1)
    marker = "procedure FinalizeInstalledMemoryManager;"
    assert source.count(marker) == 1
    source = source.replace(marker, "{$I warm_heap.inc}\n" + marker)
    source = source.replace("procedure CompactSweep;", "var CaptureSweeps: longint;\nprocedure CompactSweep;", 1)
    marker = "    CompactMedium(SmallMediumBlockInfo[I]);\nend;"
    assert source.count(marker) == 1
    source = source.replace(marker, marker.replace("\nend;", "\n  InterlockedIncrement(CaptureSweeps);\nend;"))
    # Keep the harness and RTL thread bookkeeping out of the measured pools.
    # Allocation, free, Compact, its timer and OS page return run as shipped.
    for install in ("  SetMemoryManager(NewMM);", "  SetMemoryManagerFinalizeProc(@FinalizeInstalledMemoryManager);"):
        assert source.count(install) == 1
        source = source.replace(install, "")
    test_mm = temp / MM.name
    test_mm.write_text(source)
    cmd = [str(compiler), "-n", "@" + str(config), "-Mdelphi", "-B", "-O3", "-dMM_CAPTURE_REPLAY",
           "--pinned-unit=mormot.core.fpcx64mm=" + str(test_mm), "-Fi" + str(HERE), "-Fu" + str(temp),
           "-FE" + str(temp), "-FU" + str(temp), str(HERE.parent / "compact_contention.dpr")]
    proc = subprocess.run(cmd, cwd=temp, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if proc.returncode:
        raise RuntimeError(proc.stdout[-5000:])
    return temp / "compact_contention"


def usage(pid, regions):
    bases = sorted(regions)
    covered = backed = 0
    managed = False
    for line in Path(f"/proc/{pid}/smaps").read_text().splitlines():
        mapping = re.match(r"^([0-9a-f]+)-([0-9a-f]+) ", line)
        if mapping:
            start, end = (int(v, 16) for v in mapping.groups())
            i = bisect.bisect_right(bases, start) - 1
            managed = i >= 0 and start < bases[i] + POOL_BYTES
            if managed:
                if end > bases[i] + POOL_BYTES:
                    raise RuntimeError("managed and unrelated mappings share one smaps entry")
                covered += end - start
            elif i + 1 < len(bases) and end > bases[i + 1]:
                raise RuntimeError("unrelated mapping overlaps a managed pool")
        elif managed and line.startswith(("Anonymous:", "Swap:")):
            backed += int(line.split()[1]) * 1024
    if covered != len(bases) * POOL_BYTES:
        raise RuntimeError("incomplete operating-system pool inventory")
    # Account for discarded anonymous pages, including pages subsequently swapped.
    fields = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()
    cpu_ticks = int(fields[11]) + int(fields[12])
    status = Path(f"/proc/{pid}/status").read_text()
    process_bytes = sum(int(re.search(rf"^{name}:\s+(\d+) kB$", status, re.M)[1]) for name in ("RssAnon", "VmSwap")) * 1024
    return backed, cpu_ticks, process_bytes


def run(binary, case, mode, captured_backed, captured_live):
    proc = subprocess.Popen([binary, case, mode], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, text=True)
    timeout = threading.Timer(240, proc.kill)
    timeout.start()
    regions = set()
    samples = {}
    sweeps = {}
    latency = None
    operations = 0
    payload_ok = False
    try:
        for line in proc.stdout:
            line = line.strip()
            if line.startswith("REGION "):
                regions.add(int(line.split()[1]))
            elif line.startswith("SAMPLE "):
                _, phase, completed = line.split()
                samples[phase] = usage(proc.pid, regions)
                sweeps[phase] = int(completed)
                regions.clear()
                proc.stdin.write("\n")
                proc.stdin.flush()
            elif line.startswith("batch_ops="):
                latency = dict(pair.split("=") for pair in line.split())
            elif line.startswith("OPERATIONS "):
                operations = int(line.split()[1])
            elif line == "LIVE_PAYLOAD_PASS":
                payload_ok = True
            elif not line.startswith("CAPTURE "):
                print(line, file=sys.stderr)
        if proc.wait() or not payload_ok or not operations or not latency or list(samples) != ["baseline", "idle", "work_done"]:
            raise RuntimeError("replay, allocator invariants or live payload failed")
    finally:
        timeout.cancel()
        if proc.poll() is None:
            proc.kill()
        proc.wait()
        proc.stdin.close()
        proc.stdout.close()

    if samples["baseline"][0] != captured_backed:
        raise RuntimeError("the replay did not reproduce the original backed byte count")
    if mode == "normal" and samples["idle"][0] != captured_backed:
        raise RuntimeError("default allocator changed the idle control")
    if mode == "compact" and not 0 < sweeps["idle"] < sweeps["work_done"]:
        raise RuntimeError(f"no periodic sweep under concurrent load: {sweeps}")
    slack = {name: sample[0] - captured_live for name, sample in samples.items()}
    if mode == "compact" and not 0 <= slack["idle"] <= 20_000_000:
        raise RuntimeError(f"warm compact overhead outside the target: {slack['idle']} bytes")
    return dict(mode=mode, overhead_bytes=slack, process_bytes={k: v[2] for k, v in samples.items()},
                operations=operations, work_sweeps=sweeps["work_done"] - sweeps["idle"], latency=latency,
                work_cpu_s=(samples["work_done"][1] - samples["idle"][1]) / os.sysconf("SC_CLK_TCK"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compiler", required=True, type=Path)
    parser.add_argument("--config", required=True, type=Path)
    parser.add_argument("--mm", default=MM, type=Path)
    args = parser.parse_args()
    packed = (HERE / "case.bin.gz").read_bytes()
    if hashlib.sha256(packed).hexdigest() != CASE_SHA256:
        raise ValueError("unexpected warm heap fixture")
    data = gzip.decompress(packed)
    small, medium, backed, live = struct.unpack("<4Q", data[-32:])
    if data[:4] != b"MCH1" or not 0 < live <= small + medium or backed - live < 50_000_000:
        raise ValueError("fixture does not reproduce the target overhead")
    with tempfile.TemporaryDirectory(prefix="mm-warm-") as name:
        temp = Path(name)
        case = temp / "case.bin"
        case.write_bytes(data)
        binary = build(args.compiler.resolve(), args.config.resolve(), args.mm.resolve(), temp)
        after_work = {"normal": [], "compact": []}
        for mode in ("normal", "compact", "compact", "normal"):
            result = run(binary, case, mode, backed, live)
            print(json.dumps(result), flush=True)
            after_work[mode].append(result["overhead_bytes"]["work_done"])
        if min(after_work["normal"]) - max(after_work["compact"]) < 30_000_000:
            raise RuntimeError("compact did not retain 30 MB of savings after concurrent reuse")


if __name__ == "__main__":
    main()
