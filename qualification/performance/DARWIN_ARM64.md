# Pulse quick run on Apple Silicon

Use native arm64 Python 3.9 or newer (standard library), Xcode command line tools,
a Darwin ARM64 MoonCompiler SDK, and the matching MoonORMot source and static
libraries. Pass the directory containing `core`, `lib` and `moonormot.version.inc`.
Static libraries go under `static/aarch64-darwin` in that directory or its parent.
Run from the compiler checkout with a fresh output directory.

```sh
python3 qualification/performance/tools/pulse_darwin.py "$SDK" "$ORM_SRC" "$OUT"
```

The runner builds every entry in `pulse.PROGRAMS` with the product MM and `-O3`.
For each executable it compares `list all` against `quick all`, including all
17 samples per case. It checks digest consistency and the four one-iteration
assembly calibration results. Each program has a build log, discovery log and
sample log. The combined `result.json` retains executable hashes, raw samples,
and errors. A missing or failed program makes the run fail.

`clock_gettime_nsec_np` measures elapsed awake time (`CLOCK_UPTIME_RAW`),
coordinator CPU time (`CLOCK_THREAD_CPUTIME_ID`) and process CPU time
(`CLOCK_PROCESS_CPUTIME_ID`) in nanoseconds per batch. The CPU intervals
enclose the wall interval. Where instrumented in `pulse_threads`, `worker_cpu_ns`
sums CPU time inside worker bodies. Divide by `operations` for per-operation
costs. The OS schedules all threads. There is no pinning, placement matrix,
fixed allocator row selection or hardware cycle comparison.

`proc_pid_rusage` with `RUSAGE_INFO_V4` gives resident size, current physical
footprint and lifetime peak physical footprint in bytes. In `mm` and
`mm-lifetime`, the last sample also records the footprint after 100 ms idle.
Peak footprint covers the whole program, including preceding cases.
