# x86-64 register width gate

`run_gate.py` checks three native compiler modes (`O-`, `O2`, `O3`) against
Python value oracles. It writes the generated Pascal source, expected values,
per-function output, compiler logs, and compiler SHA-256 to a new output
directory. A run fails on the first difference.

The original matrix has 720 functions and four inputs (2,880 values per mode).
`xmm_regalloc.pas` keeps a wide integer result live while a floating-point
register is released. It checks that the integer result retains its upper
32 bits when the narrowing branch is skipped. The old gate passed a compiler
that confused the XMM0 release marker with RAX; this fixture fails it on O2.
`select_width.pas` checks both x86-64 ABIs, including values above 32 bits,
and requires the surviving simple selector to use `movl`/`testb`/`cmovq`
without an extra register or branch on O2/O3.
When the full result is held only in its destination, `NoCopy` checks that
the already allocated branch temporary produces `leaq`/`testb`/`movl`/`cmoveq`
without a branch on both ABIs.
The `Hash32` pair checks that a following two-operand 32-bit multiply consumes
the equal low halves and makes the width choice dead. O2/O3 must emit only
`imull`/`leal` on both ABIs; the runtime checks high-bit inputs on both paths.
The `SignLow` pair checks a following signed 32-to-64-bit extension. When the
comparison flags are dead, both arms yield the same low half, so O2/O3 must
emit only `movslq` on both ABIs, including high-bit inputs.
`prefill_width.pas` checks a two-arm choice that writes the same 32-bit
destination. Once the first arm is proven to remain an unconditional `MOVL`,
the second arm's skipped `CMOVL` cannot lose a live upper half. The O2/O3
shape uses two CMOVs for the two results, rather than three; both outcomes run.
`width_regressions.pas` checks the neighboring source, extension, constant,
implicit wide read, and multi-result cases with fixed expected values. It runs
here so the historical Mega check counts remain tied to their original source.

The structural matrix has 480 functions and 14 inputs (6,720 values per mode).
It crosses eight signed/unsigned 8/16/32/64-bit types with comparisons,
conditional increments, source order, and five consumer shapes: selection,
Boolean flag, array address, typed noinline call, and typed store/reload.
Every generated function prints its identity and result separately. The Python
oracle models casts and signed 64-bit modular arithmetic without using the
output of another compiler as its expected value.

The 22-row `flags_fixture.py` executes inline assembly for ADC and SETcc with
the original MOV, a 32-bit self-MOV, and a deliberately wrong AND. The negative
rows show that AND changes live flags. This fixture bypasses the optimizer and
does not establish that a Pascal source reaches a particular peephole rewrite.
Four further rows verify that 32-bit shifts with counts 0 and 32 clear the
upper half, while 16-bit shift and MOV preserve it.
The structural call and store/reload rows are useful consumer controls; they
also do not prove reachability of every optimizer rewrite.

For a native toolchain build:

```text
python qualification/optimizer-core/register-width/run_gate.py --compiler <installed-ppcx64> --output <new-output-directory>
```

Use the compiler inside the installed toolchain so `$FPCBINDIR` in the base
config resolves to its units. The Linux executable and config are selected
automatically; pass `--config` when testing a different installation.
