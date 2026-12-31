# Intermediate reads during CMOV rewrites

`OptPass1CMOVcc` can reverse a conditional move and remove a later copy. It
must retain the source value until any intervening reader has run.
`OptPass2CMOVcc` can make a conditional move unconditional when a later path
overwrites its destination. It must retain the old destination until any
intervening reader has run.

`run_ir_gate.py` builds the actual peephole from this checkout with a fresh
compiler unit directory. `cmov_reorder_ir.pas` supplies harmful intermediate
register reads and memory uses, plus adjacent safe controls. On the code before
the guards, both harmful cases fail for either reader while both controls pass.
The gate checks the instruction list after each pass; it does not claim an
ordinary Pascal source currently produces those exact machine lists.

The same gate checks x86 branches with different exits, a stable CMOV source
read between complementary moves, and `MOVSXD RAX,EAX` after a width choice.
Two constant loads of the same source keep their order when moved after a
comparison that reads the destination.
It also rebuilds the AArch64 optimizer as a host test and checks different
exits, a read before the second arm overwrites a register, and a safe direct
overwrite. These checks exercise the optimizer's instruction lists; they do
not require an AArch64 runtime or claim Pascal reachability of each list.
Repeating the AArch64 case also checks that its heap-allocated tracking object
is released; the former `New` followed by `Done` leaked that object.
The AArch64 Pass1 checks that a shifted first source is not swapped with the
second source of BIC or ORN. A shifted last source and commutative AND/EON
remain foldable.
