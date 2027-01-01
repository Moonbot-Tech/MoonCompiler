# Mega effects

The forms gates compile the fixed and generated programs at O-, O2 and O3.
Atomic cases check which operands ran, how often, aliases and adjacent data.
Loop tests check a trace of values visible at reentry against answers computed in
Python. Array tests count copy, body and cleanup events after the caller exits.
The gate also checks PPU literals and runs the shared JSON suite once at O2,
including rewinding at every token boundary and virtual converter permissions.

Run with a fresh output directory and an installed SDK. On Windows use the
corresponding compiler and config in bin/x86_64-win64.

```sh
python3 -B qualification/suite/tests/mega/effects/run.py "$FPC" "$CFG" "$OUT"
python3 -B qualification/suite/tests/mega/effects/run.py "$FPC" "$CFG" "$OUT-strict" --findings
```

The second command selects just the regressions below. Both commands fail on
any mismatch. Neither accepts the former SDK results.

- NestedOffsets checks 2,112 addresses per mode with direct and computed
  indices. NestedAccess also reads and writes fields, passes them by reference
  and checks neighbouring values and the number of index evaluations.
- CopyRetry catches exceptions at one repeated call site and across a separate
  frame. GuardMatrix checks one loop each in a procedure, the main program,
  unit initialization and finalization. Each loop must catch exactly 90 errors.
- GuardFailure checks failure during construction and exceptions from cleanup.
  ArrayEffects covers 140 exits. OpenCleanup checks all 26 cases for the first
  exception, callback order and string reference counts. OpenArrayLifetime
  distinguishes the active array from earlier parameters being rolled back.
- FinallyPaths checks the order of nested cleanups on early returns, loop
  transfers and exceptions. It covers inline returns with managed locals,
  changes to the return value and cleanup that replaces a pending exception.
- CopyArrayField checks element order and both shared and last-owner releases,
  including two failures in one cleanup. Its unoptimised build also checks
  the heap report. Known lifetime probes are compared with the exact output
  in all three modes. Update their classifications when fixing either issue.
- JsonCursor checks Depth, Path, MaxDepth, Current, Skip, Rewind and copying
  from the start, a property, a scalar and a subtree. The shared JSON suite
  must report at least 455 tests and zero errors or failures. Check removal
  between name and value in both directions, typed integer limits, UTC dates
  and byte offsets with non-ASCII and control characters.
