"""Compare default and Compact allocation on the same Fragment binary and seed."""

import argparse
import csv
import ctypes
import json
import math
import os
import subprocess
import tempfile
import threading
import time
from pathlib import Path


if os.name == "nt":
    from ctypes import wintypes

    class ProcessMemoryCounters(ctypes.Structure):
        _fields_ = [("size", wintypes.DWORD), ("faults", wintypes.DWORD)] + [
            (name, ctypes.c_size_t) for name in
            ("peak_ws", "ws", "peak_paged", "paged", "peak_nonpaged",
             "nonpaged", "pagefile", "peak_pagefile", "private")
        ]

    query = ctypes.WinDLL("psapi", use_last_error=True).GetProcessMemoryInfo
    query.argtypes = [wintypes.HANDLE, ctypes.POINTER(ProcessMemoryCounters), wintypes.DWORD]
    query.restype = wintypes.BOOL


def process_bytes(process):
    if os.name == "nt":
        counters = ProcessMemoryCounters()
        counters.size = ctypes.sizeof(counters)
        if not query(int(process._handle), ctypes.byref(counters), counters.size):
            raise ctypes.WinError(ctypes.get_last_error())
        return counters.private, counters.ws
    fields = {}
    for line in Path(f"/proc/{process.pid}/status").read_text().splitlines():
        if line.startswith(("RssAnon:", "VmSwap:", "VmRSS:")):
            name, value, _unit = line.split()
            fields[name] = int(value) * 1024
    return fields["RssAnon:"] + fields["VmSwap:"], fields["VmRSS:"]


def run(binary, data, compact):
    with tempfile.TemporaryDirectory(prefix="fragment-mm-") as output:
        command = [str(binary), "baseline", "17", output, "137", "1", "64"]
        if compact:
            command.append("--compact-mm")
        env = dict(os.environ, FRAGMENT_DATA_DIR=str(data), FRAGMENT_SAMPLE_PROCESS="1")
        process = subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                   stderr=subprocess.STDOUT, text=True, env=env)
        peak = [0, 0]
        stopped = threading.Event()
        sampling_errors = []

        def sample_peak():
            while not stopped.is_set():
                try:
                    reading = process_bytes(process)
                except (OSError, KeyError) as error:
                    try:
                        process.wait(timeout=.25)  # exit can drop the address space before the PID
                    except subprocess.TimeoutExpired:
                        sampling_errors.append(error)
                    break
                for i, value in enumerate(reading):
                    peak[i] = max(peak[i], value)
                stopped.wait(0.025)

        sampler = threading.Thread(target=sample_peak)
        sampler.start()
        phases = {}
        digest = {}
        try:
            for line in process.stdout:
                if line.startswith("MM_PHASE "):
                    phase = line.split()[1]
                    phases[phase] = process_bytes(process)
                    if phase in ("warm", "drained"):
                        time.sleep(9)  # one maintenance interval at unchanged live state
                        phases[phase + "_idle"] = process_bytes(process)
                    process.stdin.write("\n")
                    process.stdin.flush()
                elif line.startswith("BENCH_PASS "):
                    values = dict(field.split("=", 1) for field in line.split()[1:])
                    digest = {k: values[k] for k in ("symbols", "signature", "book_bytes", "book_checksum")}
                else:
                    print(line.rstrip(), flush=True)
            if process.wait() or not digest or set(phases) != {
                "startup", "warm", "warm_idle", "drained", "drained_idle"
            }:
                raise RuntimeError("Fragment replay or checkpoint sequence failed")
        finally:
            if process.poll() is None:
                process.kill()
            process.wait()
            stopped.set()
            sampler.join()
            process.stdin.close()
            process.stdout.close()
        if sampling_errors:
            raise RuntimeError("could not sample process memory") from sampling_errors[0]
        if not all(peak):
            raise RuntimeError("no process memory samples")
        with (Path(output) / "samples.csv").open(newline="") as stream:
            warm = [row for row in csv.DictReader(stream) if row["phase"] == "2"]
        times = [float(row["elapsed_ms"]) for row in warm]
        epochs = sorted(b - a for a, b in zip(times, times[1:]))
        return dict(compact=compact, bytes=phases, peak_bytes=peak, digest=digest,
                    cpu_ms=float(warm[-1]["cpu_ms"]),
                    epoch_p95_ms=epochs[math.ceil(len(epochs) * .95) - 1],
                    epoch_p99_ms=epochs[math.ceil(len(epochs) * .99) - 1])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=Path)
    parser.add_argument("data", type=Path)
    args = parser.parse_args()
    expected = None
    for compact in (False, True, True, False):
        row = run(args.binary.resolve(), args.data.resolve(), compact)
        if expected is not None and row["digest"] != expected:
            raise RuntimeError("the same market input produced different results")
        expected = row["digest"]
        print(json.dumps(row), flush=True)


if __name__ == "__main__":
    main()
