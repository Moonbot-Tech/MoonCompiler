# Mega computation tests

The Forms gate runs [run.py](run.py) on the installed x86-64 compiler. Python
builds the source and computes the expected output before compilation. The
Pascal program writes the observed values, including every component of each
transform and every live output of a generated procedure. A successful compiler
exit alone cannot pass a test.

## Assessing a difference

Keep synthetic inputs as regression checks. Before changing the compiler,
reduce the failing expression, test the same operation with a variable
and an inlined argument, and follow its result into the next operation.
Check an intermediate value and the final branch independently. Two
incorrect operations can cancel each other.

Compare old and new results for each input. A formerly correct row that
now fails blocks the change even when many other rows improve. Record
differences between Delphi optimization modes separately. Do not add
special cases to reproduce contradictory results or relax an existing
check to accept a new failure.

## Running

From `qualification/suite`, use Python 3.10 or newer and a fresh output directory.

```sh
python3 tests/mega/computation/run.py /path/to/fpc /path/to/moon-base.cfg /tmp/mega-computation
```

```powershell
python tests/mega/computation/run.py $Compiler $Config $NewOutputDir
```

The default runs all 75 programs at O2 and O3. Repeat `--option` to select modes,
for example `--option O- --option O2`. Passing `--seed 4` runs only the mixed
program for seed 4. Additional `--seed` arguments select more such programs.
Use the same Python version to regenerate a specific random sequence.
For a focused check, pass one or more families, for example
`--family booleanord --family unsignedtails`. This selection excludes the
seeded programs and cannot be combined with `--seed`.

Each program gets a source file and the original reference in `expected.txt`.
Each mode records the binary, `compile.log` and `run.log`. The runner writes
accepted deviations to `known.txt` and unexpected differences to `errors.txt`.
Both identify the procedure, inputs and complete expected and actual rows.
An unexpected value, missing or extra row, timeout, compiler failure or runtime
failure fails the command. The remaining programs still run, with at most four
builds in parallel.

Use `--strict` to fail on every difference, including the known ones.
In normal mode [known.py](known.py) allows one exact alternative per reviewed
input in [three arithmetic families](../../../../../doc/KNOWN_ISSUES.md#mega-arithmetic-checks).
The alternative is computed from the independent reference before compilation.
A changed control column fails even when the number of differences stays the same.
The reference answer always passes.

The checksums bind the generated Pascal source, procedure names, input vectors,
reference values and alternatives. If a checksum changes, run the affected
family with `--strict` and review the individual differences on both targets.
Remove obsolete entries when a compiler fix becomes permanent.

When the compiler reports errors on specific generated procedures, the driver
keeps the original failure and tries the rest in a separate `retry-N` directory.
It removes only those procedures and their calls, keeping the line numbers of
the other bodies. The console lists each rejected name. The driver stops after
16 attempts per program and mode, or sooner on a timeout or an error it cannot
map. A successful retry never turns a failed build into a pass.

## Coverage and independent checks

The default generates 39,762 procedures, each exercised with 19 input triples.
That is 755,478 result rows per mode. The generator rejects repeated bodies
inside a program and checks its procedure count before compiling it.

| Programs | Calculation and reference |
| --- | --- |
| `booleanord` | [observations.py](observations.py) checks the overload, complement and preserved mask bits of Ord on direct comparisons and stored Booleans. Explicit Byte and Integer casts are separate controls. |
| `zerowidth`, `unsignedtails` | Compare zero shifts to a variable, check the width after remainder by −1 and follow a mixed 64-bit quotient or remainder through another operation and division. Check signed and unsigned casts separately. |
| `shiftpairs` | Check successive right shifts across the 32- and 64-bit count boundaries, including a narrowing cast between them. Check that widening a shifted byte cannot reintroduce bits from its original register. |
| `liverotations`, `maskedstores` | Observe each floating-point copy across swaps, rotations and a call. Check narrow updates through aliases, including surrounding cells and flags before and after the update. |
| `ordering`, `evaluations` | [consumers.py](consumers.py) checks all six relations in both directions and counts calls and exceptions in complete and short-circuit expressions. |
| `narrowcmp`, `quotientpeers` | Compare zero-extended values before and after arithmetic, including a live result. Use constants and variables in mixed division and compare the result against narrower signed and unsigned values. |
| `versions`, `shiftjoins` | Observe every copy of a floating-point extremum after independent updates and calls. Check shifts before narrowing, after a packed store and at a subsequent branch. |
| `bounds` | Check inclusive ranges and their complements for all integer widths, reversed operands, redundant limits, unchecked assignments outside subranges, overflow and division by zero. |
| `snapshots` | Copy a selected value into several locals, then update them separately across calls. Compare the sum and a position-weighted sum to catch lost copies and swapped values. |
| `transforms`, `totals` | Run the same calculations in loops, arrays and long sequences of scalar operations. Python checks all 8, 16 or 32 Walsh–Hadamard coefficients by direct signed dot products. Sums of up to 63 terms use linear and balanced expressions. The reference for `n * sum(x*x) - sum(x)^2` adds squared pairwise differences. |
| `steps`, `shifts`, `meters` | Change a field, indexed cell or pointer target and branch on the stored result. Include plain top-level procedures shifting a `var Word` left and a `var SmallInt` right through `Word`. Object methods retain the full sequence of decisions. |
| `mixed`, `convert`, `split`, `checked` | Mix signed and unsigned widths, narrow and widen through packed fields, retain both quotient and remainder, distinguish expression overflow from a failed range check. Python uses explicit widths and division towards zero. |
| `recurrences`, `scatter`, `stream` | Exercise all adjacent pairs of 16 accumulator operations, overlapping array destinations, inline calls and early loop exits. The reference advances each affected cell in evaluation order. |
| `precision`, `thresholds`, `pricing`, `blend` | Check integer conversion to Single and Double by exact integer rounding to IEEE bits. Compare finite thresholds, scaled prices, pixel channels and squared error. |
| `rolling`, `orders`, `paths`, `packets` | Compare circular histories to rebuilt windows, partial fills to sorted individual units, dynamic programming to route enumeration and variable-length encodings to repeated division. |
| `generated_1` through `generated_4` | [programs.py](programs.py) builds typed expression trees and statements with 1–16 outputs in locals, packed records or nested calls. It models each update independently in Python. Real-valued state uses exact eighths. Every generated loop executes at most five iterations. |
| `replays` | Revisit four type and seed combinations that exposed lost truncations and stale copies. Keep all 128 procedures for each combination. |
| `shifted`, `counts`, `stores`, `widen`, `complements`, `moduli` | [lifetimes.py](lifetimes.py) separates the width used for arithmetic from the width used to store the result. Vary counts across bit 31, signedness, neighbouring bytes, folded expressions and overflow checks. |
| `forks`, `boundaries`, `residues`, `decisions` | Retain several versions of the same input across branches and calls. Observe both extrema, characters derived from successive remainders, and loop exits. |
| `signflags`, `typednot`, `fullcounts` | Check a mask's numeric result and the branches that consume it. Check the value and size of a complement after nested folding. Run every shift count from 0 through 63 through the same routine before narrowing the result. |
| `membership`, `shiftedsets`, `overlaps`, `handoffs`, `guards` | [compositions.py](compositions.py) models sets, overlapping writes, packed and unpacked results, and side effects across short-circuit evaluation, exceptions and nonlocal exits. |
| `limbs`, `prefixes`, `rounding`, `elimination` | Check carries against arbitrary-precision integers, parallel prefixes against serial evaluation, rounded values against exact fractions and linear systems against determinants. |
| `zones`, `endpoints`, `subviews`, `relays`, `bindings`, `editions`, `varargs`, `visits` | [horizons.py](horizons.py) varies case labels, loop limits, overlapping open arrays, recursion, virtual calls, managed temporaries, argument lifetimes and observable side effects. |
| `fixedpoint`, `polarities`, `masks`, `radicals`, `divisors`, `stencils` | Check Currency in scaled integers, IEEE signs and infinities, wide masks on narrow fields, rounding at square roots, large constant divisors and periodic grids. |

The reference uses fixed-width wrapping for unchecked integer arithmetic.
Unsigned 64-bit bit patterns are printed as signed decimal values. The real
tests target specific conversions, exact scaled calculations, comparisons
and bit patterns. They do not cover arbitrary rounding modes or numerical stability
of general floating-point algorithms.
