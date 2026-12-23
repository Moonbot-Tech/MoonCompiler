# Integer expressions in Delphi mode

This describes the current compiler sources on Win64 and Linux x86-64.
The examples use runtime operands. An untyped literal, an explicitly
typed constant and a stored value can select different operations.

## Choosing a width

- With `Flags: Cardinal = 513`, `Flags and not Ord(Disable)` gives
  513 for False and 512 for True. `Byte(Ord(Disable))` deliberately
  limits the complement to eight bits. Keep an explicit cast when the
  field really is a byte.
- The high bit of a promoted unsigned expression survives widening.
  With `B: Byte = 1` and `K: Integer = 31`, `B shl K` stores 2147483648
  in Cardinal or Int64, and −2147483648 in Integer. For overloads
  accepting Integer and Cardinal, Integer wins. For Cardinal and
  UInt64, Cardinal wins. A cast to Integer fixes the signed view
  before any subsequent widening.
- `ByteBool` and `WordBool` can carry raw bits. For a ByteBool holding
  `$FF`, `Integer(Ord(F))` is −1 and `Int64(Ord(F))` is 255. Comparing
  the ordinal against a Byte uses eight bits, against a Word sixteen.
  Convert to Boolean first when only logical 0 and 1 are intended.
- `High(Integer)` keeps its signed type. With `C: Cardinal = 513`,
  `Int64(C * High(Integer))` gives 1101659110911.

See the [consumers](../RTL-test/semantic/ordinal_consumers_semantic.dpr)
and [typed destinations](../RTL-test/semantic/ordinal_evaluation_semantic.dpr).

## Mixed UInt64 operations

For runtime `U: UInt64` and `I: Integer`, `U + I`, `U - I` and `U * I`
operate on 64-bit unsigned bit patterns and expose an Int64 result.
A following division can still use unsigned arithmetic. With checks off,
`U = High(UInt64)` and `I = 0`, `Int64((U + I) div 2)` is `High(Int64)`.
Storing the sum in Int64 first gives −1, whose signed quotient is zero.
For a known signed difference, convert both operands before subtraction
and ensure both fit.

Range checks apply to assignments and arguments. Overflow checks apply
to the operation. Multiplying `High(UInt64)` by a signed zero gives zero.
With overflow checks enabled, multiplying 5 by a signed −1 raises
`EIntOverflow`. An explicit result cast cannot undo that check.
For a comparison of an explicitly unsigned sum with a signed function
result, the function runs once. A negative bound can settle the comparison
without evaluating the overflowing sum. A positive bound still requires it.

[Arithmetic checks](../RTL-test/semantic/mixed_integer_checks_semantic.dpr),
[operand evaluation](../RTL-test/semantic/ordinal_operands_semantic.dpr)
and [branch tests](../RTL-test/semantic/ordinal_branch_boundaries_semantic.dpr)
cover the result, exceptions, order and call counts. They do not specify
a general order for evaluating function arguments.

## Unsigned distances

In Delphi mode, the standard `Abs` interprets a Cardinal or UInt64 operand
at its own width as signed. With overflow checks off, `Abs(A - B)` for
unsigned counters 9999 and 10000 is 1. With checks on, the subtraction
can fail before `Abs`. To find the distance between arbitrary unsigned
values, compare them first and subtract the smaller from the larger.
To preserve an unsigned magnitude above `High(Int64)` in MoonCompiler,
widen it explicitly to Int128 before `Abs`. See the
[distance tests](../RTL-test/semantic/ordinal_distance_semantic.dpr).

## Inlining and compatibility

A checked value argument is evaluated before entering the function,
even when the function ignores it. A checked conversion in the
assignment to Result still runs after inlining. See the
[inline cases](../RTL-test/semantic/ordinal_checked_consumers_semantic.dpr)
and [workload tests](../RTL-test/semantic/ordinal_workload_semantic.dpr).

The [Mega computation runner](../qualification/suite/tests/mega/computation/README.md)
checks every output against the reference. See
[Known Issues](KNOWN_ISSUES.md#mixed-signed-and-unsigned-arithmetic)
for cases where Delphi itself gives contradictory answers.
