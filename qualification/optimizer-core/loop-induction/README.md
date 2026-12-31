# One evaluation of an induction seed

At O3, strength reduction used to copy the source expression for the initial
`I * K`. With `I := TakeStart()`, the copied call ran before the loop and the
original ran again for the loop bound. The gate checks the sum, call count and
evaluation order, including a loop with no body executions.

`tlooppreheadersemantics1.pp` covered empty loops and checked products, but
its starts were constants or value parameters. It could not reveal a copied
call in the start expression. This gate varies that missing input and observes
actions as well as the final sum.

It also checks two induction expressions, a start value in memory changed by
the end expression, and a plain integer start. The O3 assembly must still use
an incremented product with one call to `TakeStart`, rather than losing the
strength reduction. The earlier compiler fails the runtime check at O3; O-
and O2 are controls.

`run_gate.py` accepts `--compiler`, `--config` and `--output` for an isolated
toolchain. The gate is run in Win64 and Linux qualification.
