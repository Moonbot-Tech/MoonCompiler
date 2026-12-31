# For-loop induction seeds and bounds

At O3, strength reduction maintains `I * K` or an array address by adding a
fixed step on each iteration. Its initial value must use the same start as the
counter, after both bounds have been evaluated. The start itself must be read
once before the end. A body expression must not be substituted in a bound,
where the old counter value is still live.

`tlooppreheadersemantics1.pp` covered empty loops and checked products, but its
starts were constants or value parameters. The original `seed_once.pas` then
checked a repeated call but could pass with STRENGTH disabled. The O3 assembly
check now requires a seed before the loop and an increment inside it.

The `cases/` programs check both directions, a bound that changes the start or
multiplier, the old counter in a bound or in its own start, a `var` alias of
the counter used as the start, two external names of one counter, a dynamic
array base changed by the end, a conditional read that can trap, two dynamic
array names sharing the same elements, and
nested loops. O-, O2, O3 and O4 must agree on
exact results and call counts. The former O3 fails the new cases; normal
`Plain` and `OneInduction`
retain their previous machine instructions after the repair.

`BoundChangesStart` keeps the start from a private local or value parameter
when the end merely reads a field. Its `var` callee, local inline callee and
PPU inline callee each change that start and must still give the original
sum. The O3 assembly check requires the normal call and both inline paths.

`FactorWeights` checks a common counter across two or more products, including
an empty or short array, checked arithmetic, a write through an array alias,
changed bounds, `Continue`, and visible intermediate sums. Its O3 listing must
keep the weights outside the hot loop. `TrapOrderDistinct` gives the two
potentially failing accesses different exception classes; the first access
must still fail first. Its O3 assembly check also requires the factorization
to occur, so unchanged old code cannot pass the order test by accident.

`ContinueInduction` checks that the saved start has a type before an early
induction adjustment is constructed. Its O3 listing must still use a maintained
product rather than recomputing multiplication in the loop.

The same gate runs `tests/test/tforstep10.pp` in every mode. A runtime step
must still be checked on an empty range, including when inline exposes a zero.
An inline parameter with value one keeps the stepped counter assignment;
a source literal `step 1` retains the regular empty-for fold. The same applies
when arithmetic on the inline parameter folds to one after type checking.

`run_gate.py` accepts `--compiler`, `--config` and `--output` for an isolated
toolchain. The gate is run in Win64 and Linux qualification.
