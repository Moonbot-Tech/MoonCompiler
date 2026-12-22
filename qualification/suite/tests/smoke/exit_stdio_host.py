"""Run one Win64 DLL lifetime in a child process, including process shutdown."""
import _ctypes
import ctypes
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import re
import sys
import threading


def other_threads():
    gate = threading.Barrier(8, timeout=10)
    with ThreadPoolExecutor(8) as workers:
        list(workers.map(lambda _: gate.wait(), range(8)))


def saved_streams(dll):
    # A stale pointer can remain readable. Check the slots, never their targets.
    text = Path("exit_stdio_dll.map").read_text(errors="replace")
    base = int(re.search(r"ImageBase=(0x[0-9A-Fa-f]+)", text)[1], 16)
    slots = int(re.search(r"(0x[0-9A-Fa-f]+)\s+U_\$SYSTEM_\$\$_MAINTHREADSTDIO\s*$", text, re.M)[1], 16)
    return (ctypes.c_uint64 * 4).from_address(dll._handle + slots - base)


def main(mode):
    ctypes.windll.kernel32.SetErrorMode(0x8003)
    path = str(Path("exit_stdio_dll.dll").resolve())
    with ThreadPoolExecutor(1) as loader:
        dll = ctypes.CDLL(path) if mode == "main" else loader.submit(ctypes.CDLL, path).result()
        slots = saved_streams(dll)
        initial = list(slots)
        if not all(initial) or len(set(initial)) != 4:
            raise SystemExit("missing standard streams at DLL load")
        if mode in ("main", "live"):
            other_threads()
            if list(slots) != initial:
                raise SystemExit("unrelated thread cleared the loader's streams")
            if mode == "live":
                _ctypes.FreeLibrary(dll._handle)
            return

    # The loading thread has exited. Further threads may reuse its storage.
    other_threads()
    if any(slots):
        raise SystemExit("stale standard streams after loader thread exit")
    if mode == "free":
        _ctypes.FreeLibrary(dll._handle)


if __name__ == "__main__":
    main(sys.argv[1])
