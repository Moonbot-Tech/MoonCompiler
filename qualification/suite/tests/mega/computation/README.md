# Mega computation tests

The Forms gate runs [run.py](run.py) on the installed x86-64 compiler. Python
builds the source and computes the expected output before compilation. The
Pascal program writes the observed values, including every component of each
transform and every live output of a generated procedure. A successful compiler
exit alone cannot pass a test.

## Running

From `qualification/suite`, use Python 3.10 or newer and a fresh output directory.

```sh
python3 tests/mega/computation/run.py /path/to/fpc /path/to/moon-base.cfg /tmp/mega-computation
```

```powershell
python tests/mega/computation/run.py $Compiler $Config $NewOutputDir
```

The default runs all 25 programs at O2 and O3. Repeat `--option` to select modes,
for example `--option O- --option O2`. Passing `--seed 4` runs only the mixed
program for seed 4. Additional `--seed` arguments select more such programs.
Use the same Python version to regenerate a specific random sequence.

Each program gets a source file and `expected.txt`, plus a separate directory
per mode for `compile.log`, the binary, `run.log` and any `errors.txt`.
A mismatch identifies the procedure, its input arguments and the expected
and actual rows. A missing or extra row, timeout, compiler failure, runtime
failure or wrong value makes the command fail. The remaining programs still
run, with at most four builds in parallel. No discrepancies are allowed.

## Coverage and independent checks

The default generates 17,684 procedures, each exercised with 18 input triples.
That is 318,312 result rows per mode. The generator rejects repeated bodies
inside a program and checks its procedure count before compiling it.

| Programs | Calculation and reference |
| --- | --- |
| `snapshots` | Copy a selected value into several locals, then update them separately across calls. Compare the sum and a position-weighted sum to catch lost copies and swapped values. |
| `transforms`, `totals` | Run the same calculations in loops, arrays and long sequences of scalar operations. Python checks all 8, 16 or 32 Walsh–Hadamard coefficients by direct signed dot products. Sums of up to 63 terms use linear and balanced expressions. The reference for `n * sum(x*x) - sum(x)^2` adds squared pairwise differences. |
| `steps`, `shifts`, `meters` | Change a field, indexed cell or pointer target and branch on the stored result. Include plain top-level procedures shifting a `var Word` left and a `var SmallInt` right through `Word`. Object methods retain the full sequence of decisions. |
| `mixed`, `convert`, `split`, `checked` | Mix signed and unsigned widths, narrow and widen through packed fields, retain both quotient and remainder, distinguish expression overflow from a failed range check. Python uses explicit widths and division towards zero. |
| `recurrences`, `scatter`, `stream` | Exercise all adjacent pairs of 16 accumulator operations, overlapping array destinations, inline calls and early loop exits. The reference advances each affected cell in evaluation order. |
| `precision`, `thresholds`, `pricing`, `blend` | Check integer conversion to Single and Double by exact integer rounding to IEEE bits. Compare finite thresholds, scaled prices, pixel channels and squared error. |
| `rolling`, `orders`, `paths`, `packets` | Compare circular histories to rebuilt windows, partial fills to sorted individual units, dynamic programming to route enumeration and variable-length encodings to repeated division. |
| `generated_1` through `generated_4` | [programs.py](programs.py) builds typed expression trees and statements with 1–16 outputs in locals, packed records or nested calls. It models each update independently in Python. Real-valued state uses exact eighths. Every generated loop executes at most five iterations. |

The reference uses fixed-width wrapping for unchecked integer arithmetic.
Unsigned 64-bit bit patterns are printed as signed decimal values. The real
tests target specific conversions, exact scaled calculations and finite
comparisons. They do not cover arbitrary rounding modes or numerical stability
of general floating-point algorithms.
