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
