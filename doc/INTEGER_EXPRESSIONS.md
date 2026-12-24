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

## Integer overloads

In Delphi mode the compiler checks whether a 64-bit constant fits a
parameter before using its declared width to rank an overload. With
`P(Int64, Integer)` and `P(Cardinal, UInt64)`, `P(UInt64(1), S)` for
`S: Int64` selects the second overload. The constant fits Cardinal and
the other parameter retains 64 bits. A negative S can still raise
`ERangeError` when converted to UInt64 with range checks enabled.

The compiler evaluates conversions across the viable signatures. When
two signatures tie and both may lose range, the final comparison must
concern the same argument positions. A common parameter can still
require a checked conversion. The [overload test](../tests/test/cg/tdelphimixeduint641.pp)
checks both the function invoked and the values received. See
[remaining differences](KNOWN_ISSUES.md#mixed-signed-and-unsigned-arithmetic).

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

## Tracing a change through the compiler

Follow the value until the application observes it. A change can preserve
the printed number and still select another overload, skip a call, change
an exception or read an element from the wrong version of an array.
The table identifies the first decision and the next places to inspect.

| Starting point | How the decision travels | Controls |
|---|---|---|
| A list in a loop | [Parsing and loop variable inference](../compiler/pstatmnt.pas#L1454) depend on the expression left by [operator resolution](../compiler/nadd.pas#L3394). Converting two constructors to sets there loses positions before the [loop builder](../compiler/nflw.pas#L1129) runs. A direct list can use a [constant table](../compiler/ncgld.pas#L1335) or a snapshot. [Unrolling](../compiler/nmem.pas#L1521) must use the same element type. | Compare order, repetitions, calls before the first iteration, inferred type and overload. Include a declared variable, parentheses, a range, a set variable and a dynamic array. See [iteration tests](../RTL-test/semantic/ordinal_iteration_semantic.dpr). |
| A Boolean byte | A raw stream read can bypass [Boolean conversion](../compiler/ncgcnv.pas#L713). [Equality against a constant](../compiler/nadd.pas#L3920) can return the operand itself. [Ord](../compiler/ninl.pas#L2734), a [bitwise combination](../compiler/nadd.pas#L5122) and [Pred or Succ](../compiler/ninl.pas#L3987) can then interpret the same bits differently. | Compare the branch, equality with a constant and with a variable, the numeric result and the next operation. Exercise Boolean separately from ByteBool and WordBool. See [Boolean tests](../RTL-test/semantic/cbool_ord_domain_semantic.dpr). |
| A narrow integer or mask | [Operand selection](../compiler/nadd.pas#L3152) and [shift promotion](../compiler/nmat.pas#L1260) feed [overload ranking](../compiler/htypechk.pas#L3458) and [destination conversion](../compiler/ncnv.pas#L3202). A [folded identity](../compiler/nadd.pas#L5130) must carry the result's signedness. | Follow the top bit through a comparison, a signed and an unsigned store, Currency, Variant, text output and a typed divisor. See [destination tests](../RTL-test/semantic/ordinal_evaluation_semantic.dpr). |
| Mixed arithmetic and Abs | [System overload selection](../compiler/ncal.pas#L5008) determines the width at which Abs sees the argument. [Mixed operations](../compiler/nadd.pas#L3202) attach an unsigned evaluation marker to a signed view. [Division](../compiler/nmat.pas#L147) can consume it. A [user cast](../compiler/ncnv.pas#L3272) can end it. | Check overflow before Abs, at the next addition, after assignment and in a reversed comparison. Compare a typed constant with a variable and an untyped literal. See [distance tests](../RTL-test/semantic/ordinal_distance_semantic.dpr). |
| A checked expression with calls | [Side effects and runtime checks](../compiler/nutils.pas#L1598) inform [operand ordering](../compiler/nadd.pas#L2733). The address check and the eventual load can occur on opposite sides of a call. [Code generation](../compiler/ncgadd.pas#L104) also chooses an evaluation order. | Count calls, including an intrinsic such as AtomicIncrement. Check an invalid index, a valid index followed by a replacement, a negative bound and competing exceptions. See [operand tests](../RTL-test/semantic/ordinal_operands_semantic.dpr). |
| An inline call | [Argument temporaries](../compiler/ncal.pas#L6740) control execution before entry. [Result substitution](../compiler/ncal.pas#L8003) can change an implicit range check. [Lowering](../compiler/ncgcnv.pas#L96) must honor the same check. | Compare an ordinary call with an inlined one. Count argument reads and body entries separately. Repeat across a unit boundary with the producer source hidden. See [checked consumers](../RTL-test/semantic/ordinal_checked_consumers_semantic.dpr). |

Check the lifetime of each marker. A [tree copy](../compiler/node.pas#L1093)
copies transient flags, but the [base PPU writer](../compiler/node.pas#L849)
does not serialize them. [Conversion flags](../compiler/ncnv.pas#L1073)
and [constructor flags](../compiler/nld.pas#L1644) have their own PPU
records. For a new consumer, identify which decision must already be
encoded in the typed tree when the unit is saved.

When a review finds another consumer, add the edge here with the smallest
input that distinguishes the two behaviors. Record the expected value,
type, calls and first exception where relevant. For a change in emitted
code, compare the ordinary path as well as the failing input.
