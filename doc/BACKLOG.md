# Backlog

This list describes possible follow-up work and the contracts it must preserve.
Current observable compatibility boundaries are recorded in
[Known Deviations](KNOWN_ISSUES.md); delivered improvements are described in the
[second-release notes](RELEASE_NOTES.md).

## Active integer fixes

The three issues below remain open. The global arithmetic rewrite is on
hold. Each fix must preserve correct branches, calls and exceptions in
surrounding code, including when a value crosses a unit boundary. Check
the generated code on common paths. Keep rare expressions as tests and
avoid special rules for contradictory Delphi results.

Use the [workload test](../RTL-test/semantic/ordinal_workload_semantic.dpr)
to check deadlines, grouped delays, bitmaps, scaling bounds and time
buckets. The [checked consumer test](../RTL-test/semantic/ordinal_checked_consumers_semantic.dpr)
also follows an inverted flag through storage and an inlined call.
Restoring just the argument check can turn a correct low byte into an
exception. Check both a variable XOR operand and a complement saved in
a local, including when the next call returns an incremented Byte.
Dropping just the operand check can give zero for
`Int64((U + I) div 2)` with `U = High(UInt64)` and `I: Integer = 0`
instead of `High(Int64)`.

### Boolean mask width

Preserve the upper bits of `Flags: Cardinal` in `Flags and not Ord(B)`.
For 513 the result must be 513 when B is False and 512 when B is True.
Keep an explicit Byte mask narrow. Check the value after storage and
in subsequent arithmetic, including the checked product with
`High(Integer)` in the [consumer test](../RTL-test/semantic/ordinal_consumers_semantic.dpr).
See the [mask examples](KNOWN_ISSUES.md#further-operations-on-a-narrow-boolean-mask).

### Range checks during inlining

With `{$R+}`, passing a runtime `High(UInt64)` to an Int64 parameter
must raise `ERangeError` before the function body runs. Compare the same
call with and without inlining, including a callee loaded from a PPU.
Check that argument expressions run once and that conversions already
known to fit incur no extra checks. See the [reproducer](KNOWN_ISSUES.md#range-checks-in-inlined-functions)
and [evaluation tests](../RTL-test/semantic/ordinal_evaluation_semantic.dpr).

### Mixed UInt64 arithmetic

Fix the arithmetic domain before converting operands or checking the result.
With `U = High(UInt64)` and `I: Integer = 0`, range checking can reject
`U * I` before multiplication. Also check addition, subtraction, OR and XOR.
With overflow checking, `UInt64(5) * Integer(-1)` at runtime should raise
`EIntOverflow`. With both checks off, test the sign of `U + V` for
`V: Int64` after assignment and across a call.

The [semantic test](../RTL-test/semantic/mixed_integer_checks_semantic.dpr)
runs in both qualification jobs. It accepts only the exact outcomes listed in
[Known Issues](KNOWN_ISSUES.md#mixed-signed-and-unsigned-arithmetic) or the correct result.

Preserve the executed calls and the point of failure as well as the value.
In Delphi 12.2 Win64 with overflow checks, runtime `U = 5` and `I = -1`,
assigning `UInt64(U + I)` raises `EIntOverflow`. Comparing the same expression
with a signed function returning −1 calls the function and returns False.
A function returning 6 is also called, then the comparison raises.
Check these [branch boundaries](../RTL-test/semantic/ordinal_branch_boundaries_semantic.dpr)
and the [narrow masks](KNOWN_ISSUES.md#further-operations-on-a-narrow-boolean-mask)
through casts, assignments, overloads and additional arithmetic.
Also preserve the exception and the call count in `(U - I) + Fail`
with U = 1 and I = 3. The [evaluation test](../RTL-test/semantic/ordinal_evaluation_semantic.dpr)
checks this separately from the numerical result of the subtraction.

## Additional application compatibility checks

- [Unsigned counter distances](KNOWN_ISSUES.md#absolute-distance-between-unsigned-counters).
  Compare direct calls, aliases, explicit Int128 input and overloads supplied
  by the application. A signed interpretation fixes small backward steps
  but changes the magnitude of full-width unsigned inputs. With overflow
  checks enabled and U and V both holding 2^63 + 1, the
  [distance test](../RTL-test/semantic/ordinal_distance_semantic.dpr)
  requires an overflow on `V + Abs(U)` even when the absolute value
  passes through an Int64 variable.
- [Concatenated ordinal lists](KNOWN_ISSUES.md#concatenating-ordinal-lists-in-a-for-in-loop).
  Preserve direct list order across `+` without changing set union or
  dynamic array concatenation. Check overload selection on computed elements.

## Exception capture and unwinding

Further work on real exception handling must retain the original exception
context and the diagnostic consumers that use it. Normal-path `try/finally`
cleanup is already optimized separately. Removing diagnostic capture changes
capability; it is not an interchangeable implementation of the same contract.
Applications can configure capture through [Moon.Diagnostics](DIAGNOSTICS.md).

## Dispatch and temporary ownership

More selective lowering of `case` statements remains possible. A useful rule
must account for selector distributions, branch cost and code size. Grouped
labels that share one action already have their own optimized path; a general
jump-table or tree policy needs evidence for distinct actions and `else` too.

Further elimination of managed temporaries must prove ownership across calls,
mutation, custom Variant operations and exceptions. Dynamic-array value
parameters keep reference ownership; their normal Win64 cleanup no longer needs
the previous small outlined wrapper. Do not substitute `const` semantics for
a value parameter to remove work.

For Variant arithmetic, a worthwhile transformation should remove an entire
temporary, copy or manager call while preserving custom dispatch and
finalization. Small instruction changes inside the existing ABI need stronger
evidence before adoption.

## Growing text and buffers

Possible improvements include formatting numeric pieces directly into an owned
string's tail and reducing temporary strings in concatenation. They must keep
evaluation order, formatting semantics, alias safety and exception behavior.
Builder and container growth changes also need to account for retained memory,
not just allocation counts. Existing reserved-capacity and reuse paths remain
the first choice when the application already knows its output size.

Allocator experiments must also cover combined ownership and copy-on-write,
small and medium growth, and large realloc-copy phases. Isolated allocation
loops alone do not establish a benefit for that combined workload.

## Unified decimal formatting

`FormatFloat`, `Format`, `FloatToStrF`, and `Str` use different digit-generation
paths. A coherent follow-up would share a digits/exponent/sign/guard/sticky core,
retain a separate fixed-point path for `Currency`, and qualify all APIs on
Delphi, Win64 and Linux. The observable boundary is described in
[Known Deviations](KNOWN_ISSUES.md#floating-point-edge-cases).

## Debug location of captured locals

Generated code accesses a captured local through its closure field, but DWARF
can still describe the original stack slot after capture remapping. A complete
repair must describe the closure-based location before and after closure
creation, including nested and escaped captures, without dropping the variable
from debug information. This concerns debugger inspection, not the generated
program's access to the value.

## Experimental code placement

The code-placement draft is off by default. Its bounded relaxation can leave
one internal jump target near a cache-line end in the Linux Unicode and wide
`TStringHelper.Split` forms. The qualification fixture names those exact forms;
it does not allow an arbitrary replacement or an additional violation.

A follow-up must make padding decisions converge without relying on a fortunate
layout or excessive relaxation passes. Increasing the retry limit alone was not
accepted as a general solution. See [Code placement](OPTIMIZER.md#code-placement).

## Deferred small-free backlog

The allocator has no idle or background drain for queued small frees. Under
sustained contention on one size class, pools can retain storage after the live
object population falls. The empty-pool handoff does not itself bound pending
queues. A further repair needs a defined completion or backpressure policy and
measurements of allocation/free latency, contention and retained memory. Merely
processing several more pools in one slow free does not establish such a bound.

## Address hoisting in loops with writes

The current static-address hoist is restricted to read-only inner loops. A
broader rule must account for aliasing, useful memory operations, register
pressure, short trips and executed padding. Its acceptance matrix must include
both aliasing and nonaliasing buffers at controlled placements. Removing one
address instruction does not by itself establish a profitable general rule.
