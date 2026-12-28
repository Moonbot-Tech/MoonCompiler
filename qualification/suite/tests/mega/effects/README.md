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

The second command requires correct results for all open findings. It
currently exits with failure. The routine gate reports these precise cases.

- NestedOffsets checks 2,112 offsets per mode, including direct and computed
  indices. On x86-64 only, the routine gate reports the five measured pairs
  of strides with their exact erroneous scales. Other wrong offsets fail.
- JsonCursor compares both readers with Delphi. The known results are a
  containing object on a property name and a stale property after Rewind
  followed by a Skip that consumes the root.
- ArrayEffects covers 94 exits. It checks both the number of callbacks and
  the identities of the strings left referenced when a finalizer throws.
- CopyRetry runs controls for normal return and catching outside the caller.
  Strict mode also checks two failing paths inside a loop in the same frame.
  Reuse of temporary storage makes the extra cleanup count variable.

See [known deviations](../../../../../doc/KNOWN_ISSUES.md).
