# Known Deviations

This file contains only observable boundaries of the supported MoonCompiler
profile: Delphi-compatible source on Win64 and Linux x86-64 in Debug and
Release, and, in the last section, the exact environment failures the
qualification accepts. A compiler crash, miscompile, ABI break, or build
failure outside the exact cases below remains a regression. Deferred speed work
belongs in the [Backlog](BACKLOG.md).

## Unsupported RTL surface

### `TUCA_VariableKind.ucaIgnoreSP`

`ucaIgnoreSP` currently follows the same Unicode Collation Algorithm path as
`ucaShifted`; it has no separate implementation. The other UCA modes are not
covered by this limitation.

## Exact compile-time limitations

These forms are pinned by standalone fixtures. The accepted boundary applies
only to the named form and outcome; it does not permit a broader compiler
failure.

| Form | Current boundary |
|---|---|
| FPC #41541 | A generic nested type loaded from a PPU can terminate the compiler internally. |
| FPC #41594 | Nested generic types in a generic method signature can terminate the compiler internally. |
| FPC #41598 | A self-referential managed generic record terminates the Linux x86-64 compiler internally; the current Win64 compiler accepts the fixture. |
| FPC #41614 | An overload between a generic array and an open array is rejected because the implementation header is not matched to its declaration. |
| FPC #41679 | A self-specialized generic record with a nested record type terminates the Linux x86-64 compiler internally; the current Win64 compiler accepts the fixture. |
| QP-32 | A nested generic callback returning another generic `reference to function` is rejected after the specialization scanner loses the outer declaration boundary. [Fixture](../qualification/suite/fixtures/tracker/qp-32/qp_32.dpr). |
| QP-53 | A nested specialization of a generic record inside an aggregate remains behind a fail-closed guard; merely removing the guard causes a compiler AV. [Fixture](../qualification/suite/fixtures/tracker/qp-53/qp_53.dpr). |
| `tw40453.pp` | `generic set of T` inside a generic procedure conflicts with the `System` definition at O2/O3. |
| `tw41282.pp` | A nested procedure capturing `var ShortString` causes internal error `200409241` at O2/O3. |
| `-Fa<unit>` without a PPU | A unit named with `-Fa` that has no compiled PPU on the unit path and must be compiled from its source ends in internal error `2026032615` (`ctask.pas`, `finishmodule` → `do_recompile`), with every compiler of the RTL profile stand and the product toolchain alike. The product runtime prefix (`-Fafpwinmonitor` and the Linux units) always has installed PPUs and is not affected; a program that needs such a unit lists it in `uses` instead. |

The five FPC issue fixtures are in
`qualification/suite/fixtures/known`; the two `tw*` fixtures are inherited
from `tests/webtbs`.

## Accepted language and runtime differences

Devil tracks the numbered cases in the table below. The linked RTL and
ownership tests cover the corresponding lifetime and API boundaries. A
different failure or a failure outside the listed forms remains a regression.

| Surface | Boundary |
|---|---|
| C-style Boolean payload and raw RTTI (`dvl-0004`, `dvl-0049`) | MoonCompiler keeps one consistent signed `ByteBool`/`WordBool`/`LongBool` domain. The public `Rtti` facade reports Delphi `tkEnumeration`, while raw `PTypeInfo.Kind` remains FPC `tkBool` so its storage metadata stays coherent. Raw `Ord`/bitwise payloads can therefore differ from Delphi although logical comparisons agree. |
| Delphi oracle inconsistencies (`dvl-0006`, `dvl-0009`, `dvl-0010`) | The measured Delphi result contradicts mathematics or another Delphi form; MoonCompiler is not fitted to the inconsistent result. |
| Static `TRttiContext.GetTypes` (`dvl-0008`) | The static executable catalogue deliberately includes more linked types than Delphi because automatic command discovery consumes them. |
| RTTI alias names (`dvl-0014`) | Names expose the real FPC aliases (`UnicodeString`, `AnsiString`); type identity and layout are preserved. |
| Ambiguous untyped real literals (`dvl-0016`, `dvl-0027`) | A `Double`/`Currency` overload or expression can be resolved differently. Product code uses an explicit type in this rare ambiguous form. |
| Accepted FPC syntax (`dvl-0020`, `dvl-0024`, `dvl-0025`, `dvl-0034`, `dvl-0038`) | MoonCompiler accepts several FPC extensions that Delphi rejects. This does not alter valid Delphi-compatible source. |
| Rare rejected forms (`dvl-0021`, `dvl-0022`) | `varargs` without `external` and an element outside a `set` domain are not supported product forms. |
| Explicit source mode (`dvl-0023`) | A source-level `{$mode ...}` directive naming a mode other than Delphi (`objfpc`, `fpc`, `tp`, ...) switches that unit to it under FPC rules; `String` stays Unicode. `{$mode delphi}` is a no-op while the product configuration's Delphi profile is active, and `{$mode delphiunicode}` only adds the system source code page, as in Delphi (see [Compiler Fixes](COMPILER_FIXES.md#mode-delphi-repeated-inside-a-unit)). |
| Side effects and `inline` (`dvl-0056`) | Two side-effecting calls retain the same sequential semantics whether or not they inline; DCC64 changes the measured order after inlining. |
| Call argument order (`dvl-0069`) | Pascal leaves the evaluation order of ordinary call arguments unspecified. In `Apply(ReadByte, ReadBool)`, MoonCompiler evaluates the right argument first and Delphi 12.2 Win64 evaluates the left one first. Both build open-array constructors left to right in the tested forms. Read fields from a shared stream into locals in wire order before the call. [Comparison](../qualification/suite/tests/devil/findings/dvl-0069-call-argument-evaluation-order/FINDING.md). |
| Case-insensitive text search of plain ASCII (`AnsiSameText`, `StartsText`, `EndsText`, `ContainsText`, `ReplaceText`, `StringReplace` with `rfIgnoreCase`, `TStringList.IndexOf`/`IndexOfName` with `UseLocale`) | Text made only of printable ASCII (`$20..$7E`) is compared by ASCII case folding without a locale call; everything else goes through the locale as before. On Windows this is exactly what `CompareStringW(NORM_IGNORECASE)` and `LCMapStringW(LCMAP_UPPERCASE)` answer for such text in every locale, Turkish and Azeri included (the RTL does not pass the linguistic-casing flags). On Linux the RTL folds through `towupper` of the process locale, and under `tr_TR`/`az_AZ` that maps `i` to a dotted capital I: there `AnsiSameText('i', 'I')` is `True` in MoonCompiler and `False` in the locale routine. |

### Variant text carrier

In a late-bound Variant call, Delphi 12.2 and MoonCompiler/Win64 carry `Char`
and `WideChar` as `varOleStr`; Linux uses `varUString` because its RTL has no
Windows BSTR ABI. The text is identical, but a custom `TInvokeableVariantType`
that reads raw `VType` can observe the carrier. The exact oracle is
[`variant_char_dispatch.pas`](../qualification/suite/tests/smoke/variant_char_dispatch.pas).

### Floating-point edge cases

- `RoundTo` is exact for the binary input under the supported nearest/even FP
  environment, including decimal half-boundaries, values outside `Int64`,
  subnormals, signed zero, and the finite limits of `Single`, `Double`, and
  native `Extended`. Code that directly changes the hardware rounding or
  denormal controls must restore them before calling the product RTL; reading
  that state on every ordinary call was rejected because it doubled the hot
  path cost. The wider foreign-state oracle remains in
  [`numeric_edge_contracts.pas`](../qualification/suite/tests/research/numeric_edge_contracts.pas).
- `Mean`, `Variance`, and `StdDev` are qualified for ordinary finite server
  data. Same-sign values whose intermediate sum overflows, exact cancellation
  of extreme magnitudes, subnormal residues, and externally modified x87/SSE
  control state may differ from an exact rational calculation. Their direct
  algorithms deliberately avoid a software exact/scaled wrapper on every
  ordinary call. `Norm` keeps its separate scaled sum-of-squares repair because
  it avoids overflow without slowing the normal path. The same research probe
  preserves the exact and altered-FPU-state counterexamples.
- Some negated unordered comparisons over NaN differ from Delphi. Omni pins
  the five `fb1/fb3` forms; general IEEE optimizer semantics remain unchanged
  for those unused expressions.
- `-0.0 + +0.0` becomes positive zero, while Delphi preserves negative zero in
  the measured expression. Ordinary conditional selection over `+0/-0` is
  fixed and is not part of this boundary.
- `FormatFloat` and the `Format`/`FloatToStrF`/`Str` family use different digit
  generators, so binary64 half-boundaries and negative zero are not rendered
  uniformly. A safe repair requires one decimal core and a complete
  cross-API, cross-platform matrix; Delphi itself is not consistent across all
  four APIs. This work remains in the [Backlog](BACKLOG.md).

### Weak interface fields

- **Targets.** A weak interface field can track a Pascal object that exposes
  its identity through `IObjectInstance` and shares the holder's `System`
  runtime. Assigning an external COM object without that identity, or an
  object from a DLL with a separate `System`, produces runtime error 228
  (`EIntfCastError` with `SysUtils`). The previous field value is preserved.
  If the target implements interfaces without reference counting, its owner
  controls destruction even while an ordinary interface local exists.
  A class-typed field such as `[Weak] Parent: TObject` remains an ordinary
  object pointer and can still point at a destroyed object. [Interface lifetime test](../RTL-test/semantic/weak_interface_fields_semantic.dpr).
- **Multiple threads.** If another thread can release the last strong owner,
  use the same lock for that release and for copying the weak field into a
  strong local. Then use the local after unlocking. Testing the field for
  `nil` and reading it again leaves a race between the two operations.
- **Writable arguments and raw memory.** An ordinary `var` or `out` interface
  parameter requires a strong variable. Pass a local, then assign the result
  back to the weak field. For `var`, initialize the local from the field first.
  Use typed assignment for records containing weak fields. Bytewise `Move`,
  `FillChar` and pointer writes bypass the RTL's tracking of field addresses.
- **Thread-local RTTI properties.** A class property backed directly by a weak
  field inside a `class threadvar` record requires an accessor method when
  property RTTI is emitted. Direct access to the record field is supported.
  [PPU and compile-time checks](../qualification/rtl-ownership/cases/RttiWeakPpu.dpr).

### Record, lifetime, and RTTI boundaries

- Two anonymous variant-record forms have different offsets from Delphi:
  `fty-anon-varpart-arm-hi` and `fty-anon-varpart-arm-lo`. Do not use such a
  record as a shared binary ABI without an explicit layout check.
- Delphi permits a runtime inline `const` to be passed to a `var` parameter
  with a warning. MoonCompiler rejects it consistently as read-only. The exact
  negative check is
  [`inline_const_var_parameter_rejected.pas`](../qualification/suite/tests/smoke/inline_const_var_parameter_rejected.pas).
- Repeated managed interface function results can be released at a different
  intermediate point. All objects are released by scope exit; product code
  must not depend on the temporary refcount between statements. This also
  applies when an automatically inlined helper calls a record constructor
  that raises after acquiring an interface. At O3 the temporary can keep
  its owner alive until the outer routine exits. Use explicit cleanup in
  the constructor's exception handler when the resource must close at the
  point of failure.
- Direct RTTI method calls on Linux x86-64 require an invocation backend.
  Add `ffi.manager` to the application's `uses` when it calls
  `TRttiMethod.Invoke` directly. `System.JSON.Serializers` already includes
  the manager. Field access via `TRttiField.GetValue` and `SetValue` works
  independently of that backend.
- `TRttiContext.GetTypes` is qualified for statically linked executables.
  Registration, interposition, and removal of RTTI from dynamically loaded or
  unloaded packages are not implemented.

### Custom attributes on method parameters

A parameter annotated with a custom attribute compiles and appears in
`TRttiMethod.GetParameters`, but its `GetAttributes` returns an empty array.
This matters to frameworks that infer argument binding or validation from
parameter annotations. Put the binding on the method or supply an explicit
mapping from parameter name to binding. Class and method annotations are
available through RTTI. [Parameter attribute probe](../qualification/suite/tests/known/rtti_parameter_attributes.pas).

### First access to custom attributes and method lifetime

Two threads calling `GetAttributes` for the first time on the same field
or instance method can see different results. While one constructor is
running, the second thread can observe an unfilled slot. If a constructor
raises, the descriptor can keep a partial result. Types and both kinds of
properties can instead run a constructor more than once under contention.

If workers need shared metadata, resolve the attributes they will use on
one thread before starting them. Keep the context alive and avoid
`DropContext` while readers are active. A new cache needs its own warm-up.
Do not rely on retry after a failed constructor.

The instance method descriptor also drops its array without freeing the
attribute instances when the cache is cleared. Keep attributes lightweight,
without resources that require destructor cleanup. Callers borrow the
instances and must not free them.

### Changing component ownership from a resource callback

Keep the root and recipients of local property references alive until
`ReadComponent` returns. During interface lookup or a property setter,
destroying a recipient that the same reader still has to populate can leave
a pending local reference to it. Schedule that ownership change after the
load. References waiting in the global resolver have separate lifetime
tracking.

### Zero-width regex separators

With empty matches explicitly enabled, Moon skips a zero-width separator
exactly at `StartPos`. Delphi 12.2 splits there. For example, on
`ABC` the pattern `(?=B)` starting at position 2 returns one field in
Moon and two in Delphi. A consuming separator at that position is applied
in both SDKs.

### Fractional seconds before the Unix epoch

`DateTimeToUnix` in SDK 2.6.1 rounds a fractional timestamp before
1970 down to the previous second. Delphi 12.2 Win64 truncates it toward
zero. For example, 1969-12-31 23:59:59.875 UTC gives −1 in Moon and 0
in Delphi. Whole seconds agree. Choose an explicit rounding rule when
deriving second-based keys for historical data.
[Pre-epoch conversion probe](../qualification/suite/tests/known/datetime_to_unix_pre_epoch_fraction.pas).

### Aborting a queued callback

If a callback posted with `TThread.ForceQueue` raises `EAbort`,
`CheckSynchronize` propagates it and leaves later callbacks for the next
call. Delphi 12.2 Win64 continues draining the queue. Handle an expected
cancellation inside the callback when subsequent updates must run in the
same call to `CheckSynchronize`.

### Linux `Extended`

On Linux x86-64, `Extended` is the native 10-byte x87 type; Delphi 12.2 Win64
uses an 8-byte `Double` representation. Use explicit `Double` in persisted
records, wire formats, shared memory, and cross-platform binary APIs. Changing
only the size would break the RTL and SysV ABI, so this is a target contract,
not a partial compatibility fix. Delphi-mode math intrinsics already use the
qualified Delphi result-width rules; explicit `CExtended` remains 80-bit.

### Clearing local secrets

Release may remove ordinary assignments to local variables whose values are
never read again, including zeroing before a routine returns. Explicit
`FillChar`, `FillByte`, `FillWord`, `FillDWord`, `FillQWord` and `Move` operations
retain their local-buffer writes at routine exit, including small operations
expanded by `MEMINLINE` and inline helpers loaded from PPU.

Use an explicit clearing operation on the intended buffer. It clears only
that storage when execution reaches the call; it does not clear other copies
of the secret or protect a path which exits before the clearing operation.

### Concatenating ordinal lists in a for-in loop

Delphi 12.2 Win64 visits `for I in [3, 1] + [2, 1] do ...` as 3, 1, 2, 1.
MoonCompiler can interpret the addition as a set union and visit 1, 2, 3.
Write one direct list, `for I in [3, 1, 2, 1] do ...`, to preserve order
and repetitions. Parentheses around the whole list, ranges and set variables
use set semantics. See the [iteration test](../RTL-test/semantic/ordinal_iteration_semantic.dpr).

For inferred loop variables, mixed integer types and computed operands can
still select a different overload. For example, with Byte variables A and B,
Delphi infers Byte in `for var N in [A, B and 2]` and MoonCompiler infers
Integer. Declare the loop variable explicitly when its width matters.

### Absolute distance between unsigned counters

With overflow checks off and two UInt64 variables holding 1000 and 1001,
`Abs(A - B) > 1000` is false in Delphi 12.2 Win64 and true in MoonCompiler.
The subtraction wraps to `High(UInt64)`. Delphi interprets the bits as
Int64 before taking the absolute value. MoonCompiler widens the unsigned
value to Int128 and keeps it positive. For two Cardinal operands the
corresponding widening is from Cardinal to Int64.

For nonnegative ticks that fit in Int64, use `Abs(Int64(A) - Int64(B))`.
For arbitrary UInt64 values, compare them first and subtract the smaller
from the larger. With overflow checks enabled, unsigned subtraction
itself can fail before `Abs` runs. See the
[distance test](../RTL-test/semantic/ordinal_distance_semantic.dpr).

### Signed division overflow on Linux x86-64

For variable operands `Low(Int64) div -1` with checks off, the quotient
cannot fit in Int64. The Linux RTL can report `EDivByZero` where both
Win64 compilers report `EIntOverflow`. Check the operands before division
if the caller needs to distinguish the two failures. The
[division test](../RTL-test/semantic/ordinal_checked_consumers_semantic.dpr)
also requires an actual zero divisor to raise `EDivByZero`.

### Mega arithmetic checks

The [computation runner](../qualification/suite/tests/mega/computation/README.md)
keeps the reference result for every input. The table describes the only
additional rows accepted by [known.py](../qualification/suite/tests/mega/computation/known.py).
The counts are observations per build mode on Win64 and Linux x86-64.
They are not error budgets.

| Family | Rows | Exact alternative | Controls that must still match |
|---|---:|---|---|
| `booleanord` | 1,824 | Only the implicit complement and its AND result retain the low eight bits. | Overload selection, explicit Integer mask and explicit Byte cases |
| `zerowidth` | 874 | The folded shift reports size 8 and value −1, or the folded remainder reports size 8. | Size and value from a live shift operand, width with a variable divisor |
| `unsignedtails` | 228 | The implicit quotient equals the signed reference for that input. | Both explicit signed and unsigned quotients |

The [ordinal test](../RTL-test/semantic/ordinal_consumers_semantic.dpr)
also checks argument evaluation, widening, overloads and exceptions. It
prints `KNOWN` for the exact alternate results. A zero result after the
second Word complement and a lost call on the right of a comparison remain
[hard failures](../RTL-test/semantic/ordinal_branch_boundaries_semantic.dpr).

### Mixed signed and unsigned arithmetic

With `{$Q-}{$R-}`, take `A: UInt64 = $C000000000000001` and
`D: Int64 = -2`. In `((A mod D) * 2) div 2`, MoonCompiler divides the
product as a signed value and returns −4611686018427387903.
Delphi 12.2 divides it as unsigned and returns 4611686018427387905.
OR and XOR after a mixed division or remainder can also affect the
interpretation of a later division.
Choose the intended interpretation explicitly before the final division.
Both compilers agree on `UInt64((A mod D) * 2) div 2` for the positive result
and `Int64((A mod D) * 2) div 2` for the negative result.

For runtime operands `U: UInt64` and `I: Integer`, MoonCompiler can check
the range of `U` before computing `U * I`. With range checking enabled,
`High(UInt64)` times zero then raises `ERangeError`. With only overflow
checking enabled, 5 times −1 returns −5 where Delphi raises `EIntOverflow`.
With both checks off, `(U + V) < 0` for `V: Int64` can take the signed
branch even when Delphi compares the sum as unsigned. With overflow checks
on and runtime inputs 5 and −1, `UInt64(U + I) < 6` can return True where
Delphi 12.2 Win64 raises `EIntOverflow`.

An early conversion to Int64 can change which exception is raised and
whether a later call runs. The following examples use variable operands
with range and overflow checks enabled unless specified.

| Operation | MoonCompiler | Delphi 12.2 Win64 |
|---|---|---|
| `High(UInt64)` or `2^63` combined with signed zero by `*`, `+`, `-`, `or` or `xor` under range checking alone | `ERangeError` | Zero for multiplication, original bits otherwise |
| `High(UInt64) * ShortInt(Ord(B))`, B false | `ERangeError` | 0 |
| `High(UInt64) * (Ord(B) - 1)`, B false | `ERangeError` | `EIntOverflow` |
| UInt64 holding `High(Int64)` plus 1 | `EIntOverflow` | 9223372036854775808 |
| `High(UInt64)` plus 2 | `ERangeError` | `EIntOverflow` |

If the sum on the left of a comparison raises before the right operand
runs, that operand's side effects are lost. Evaluate required calls in
separate statements. The [comparison test](../RTL-test/semantic/mixed_integer_checks_semantic.dpr)
requires the right-hand call exactly once for `U = 5`, `I = -1`, limit 6.

Choose the domain of both operands before computing. A cast of the final
result cannot undo a failed operand check. See the
[follow-up](BACKLOG.md#mixed-uint64-arithmetic) and [semantic test](../RTL-test/semantic/mixed_integer_checks_semantic.dpr).

With range checks alone, `V := Int64(U + I)` can raise `ERangeError`
for `U = High(UInt64)`, `I: Integer = -1`. Delphi stores −2. The
[consumer test](../RTL-test/semantic/ordinal_consumers_semantic.dpr) also
checks the next comparison if the assignment succeeds. For a runtime
`D: Int64 = -1`, Delphi evaluates `(V div U) < D` as True.

### Range checks in inlined functions

With `{$R+}`, passing a runtime `UInt64` holding `High(UInt64)` to
`function Pass(X: Int64): Int64` with body `Result := X` should raise
`ERangeError`. At `-O3`, automatic inlining can return −1 instead.
This also affects some narrower conversions. Check the value against
the parameter type's bounds before calling. For this example,
`-OoNOAUTOINLINE` restores the check. [Active work](BACKLOG.md#range-checks-during-inlining).

An explicitly inlined function that ignores a value parameter can also
enter its body without evaluating a required check. With `{$R+}{$Q+}`,
passing a variable holding `High(UInt64)` to an Int64 parameter can lose
`ERangeError`. Passing `D + 1` with `D: Int64` holding `High(Int64)` can lose
`EIntOverflow`. The [checked consumer test](../RTL-test/semantic/ordinal_checked_consumers_semantic.dpr)
counts calls and entries into the function independently.

An inline function returning Byte can also lose the check on
`Result := X + 1`. With an Integer parameter holding 255 and range checks
enabled, the function may return zero instead of raising `ERangeError`.
For this calculation check that X is between −1 and 254 before adding.
An explicit Byte cast requests truncation and does not restore the check.

### Complement of a shifted narrow zero

With a runtime `K: Integer`, folding a zero shifted left or right before
applying `not` can give an eight-byte complement instead of four bytes.
The affected operands are ShortInt, Byte, SmallInt, Word, Integer and
Cardinal. For Byte, Word, Cardinal and an untyped zero the widened result
can be −1 instead of 4294967295. This also affects comparison with zero,
division, right shifts and overload selection. With overloads for Integer,
Cardinal, Int64 and UInt64, `not (Byte(0) shl K)` can select Int64 instead
of Integer. A live Byte shifted by K can select Cardinal instead of Integer.
For a constant low 32-bit mask use `Int64(High(Cardinal))` when the count
has no side effects.

With overflow checks, subtracting a Word holding 1 from
`not not (Cardinal(0) shr K)` can yield −1 instead of `EIntOverflow`.
For 8- and 16-bit operands and Integer, the width of `not (I mod (-1))`
can be 8 instead of 4. Use `SizeOf(Integer)` for a four-byte layout.

### Further operations on a narrow Boolean mask

MoonCompiler can evaluate `not Ord(B)` as a byte. For a runtime Boolean
`B = False`, this gives 255 instead of −1 when widened to `Int64`.
For True the result is 254 instead of −2. With an Integer mask of 4095,
`Mask and not Ord(TrueFlag)` then returns 254 instead of 4094. This can
also affect argument passing, multiplication and comparisons with zero.
With `W: Word = 65535`, the expression `Int64(not (W and not Ord(B)))`
gives 65280 instead of −65536 for False and 65281 instead of −65535 for True.
The intermediate AND occupies two bytes instead of four.
To request a signed 32-bit complement, use
`Int64(not (Integer(W) and not Integer(Ord(B))))`.

Also, `(not Ord(B)) shr 1` can yield 127 instead of 2147483647.
Use `(not Integer(Ord(B))) shr 1` for a 32-bit mask. An explicit
`Byte(Ord(B))` intentionally requests a byte.

For a runtime `F: ByteBool = True` and `U: UInt64 = 1`, the expression
`Int64(U + (Ord(F) or 1))` can return 0 instead of Delphi's 256.
Use `Byte(Ord(F))` for the raw byte. For a logical 0 or 1, use
`if F then N := 1 else N := 0`. The [evaluation test](../RTL-test/semantic/ordinal_evaluation_semantic.dpr)
also checks signed uses where a blanket zero extension changes the answer.

For an Integer variable `I = -1`, `(not Ord(B)) xor I` can produce
−256 or −255 instead of 0 or 1. Storing the complement in an Integer
before the XOR can give the same wrong result. Use `not Integer(Ord(B))`
before the first assignment. A subsequent Byte argument may appear to
work only because the inlined call lost its range check.

For False, storing `Cardinal(not Ord(B)) xor High(Cardinal)` produces
`$FFFFFF00` instead of zero. Widen before the complement with
`Cardinal(not Integer(Ord(B)))`. The [consumer test](../RTL-test/semantic/ordinal_consumers_semantic.dpr)
also checks the subsequent unsigned subtraction.

With `Flags: Cardinal = 513` and a runtime Boolean `B = False`,
`Flags and not Ord(B)` can return 1. Use `Flags and not Cardinal(Ord(B))`
to preserve the upper bits and return 513. [Active work](BACKLOG.md#boolean-mask-width).

### A signed type bound in Cardinal arithmetic

With overflow checks on, `Int64(Flags * High(Integer))` can raise
`EIntOverflow` for a Cardinal holding 513. Delphi 12.2 Win64 computes
1101659110911. MoonCompiler treats this positive bound like an untyped
constant and can multiply in 32 bits before widening. Use
`Int64(Flags) * High(Integer)` to widen before multiplication.
The [consumer test](../RTL-test/semantic/ordinal_consumers_semantic.dpr)
checks both operations and the branch that consumes their product.

### Checked subtraction from a literal zero

With `{$Q+}{$R-}`, assigning `Cardinal(0) - U` to Int64 can yield
4294967295 for a Cardinal or Word variable holding 1. Delphi 12.2 Win64
raises EIntOverflow. Check for underflow explicitly when the left
operand is a literal. The [late constant test](../RTL-test/semantic/checked_late_constants_semantic.dpr)
covers the separate case where the left operand becomes zero during optimization.

### Comparing a raw Boolean byte with True

If a byte such as 255 is copied directly into a Boolean variable B,
MoonCompiler can simplify `B = True` to B. In that case `Ord(B = True)`
returns 255 and the branch runs. Delphi 12.2 Win64 returns 0 and skips
the branch. With normal Boolean values 0 and 1 the results agree.
For external data, read a Byte and compare it with 1 before assigning
the result to a Boolean.

### Overload selection after a shift

With overloads taking Byte, Integer and Cardinal, `Pick(Ord(B) shl 0)`
for a runtime Boolean selects Cardinal in MoonCompiler and Integer in
Delphi 12.2 Win64. Use `Pick(Integer(Ord(B) shl 0))` for the signed overload.
The [ordinal test](../RTL-test/semantic/ordinal_consumers_semantic.dpr)
covers direct ordinals, Byte masks and hidden receiver and result arguments.

### Complement of a shifted Integer zero in Delphi Win64

For a runtime `K: Integer = 4`, `Int64(not (Integer(0) shl K))` gives −1
in MoonCompiler. Delphi 12.2 Win64 gives −1 with optimization off and
4294967295 with optimization on. MoonCompiler keeps the signed result
in both modes. If the count has no side effects, use `Int64(-1)` for all
64 bits or `Int64(High(Cardinal))` for just the low 32.

### Other inconsistent Delphi 12.2 Win64 arithmetic results

For runtime `A: UInt64 = $8000000000000003` and `E: Int64 = -1`, DCC64
reported True for `E < (A div Int64(1))` and False for the reversed
`(A div Int64(1)) > E`. MoonCompiler reports False for both. Delphi also
gave different results for `(A div Int64(-1)) div (-1)` and `(A div E) div E`.
MoonCompiler returns zero for both. For a Byte holding 13, Delphi returned
13 for `B mod (-1)` with optimization on and zero with it off. MoonCompiler
keeps the zero remainder. The Mega width test checks the type of the
complement separately from this inconsistent Delphi result.

## External assemblers on Win64

With SDK 2.6.0, `-Amasm` can emit `ALIGN 32` in a segment that does not
allow that alignment, and placeholder directives for DWARF frame data.
Microsoft ML64 rejects the resulting assembly file. Use the default internal
PE/COFF assembler for Win64 builds.

The external GNU assembler route (`-Aas`) can also fail when linking
separately compiled units that instantiate the same generic. Rebuilding
Integrated Mega with that switch on SDK 2.6.0 reports duplicate comparer
methods, VMTs and RTTI symbols. Its standard PE/COFF build links successfully.

## External GNU linking of Win64 DLLs

The optional external GNU linker route (`-Xe`) has a known failure for Win64
libraries containing the RTL's unwind sections. The compiler emits a dummy
code-to-`.pdata` relocation to retain exception metadata during section garbage
collection. GNU `ld --shared` rejects that relocation with `0-bit reloc in dll`;
the legacy base-file/`dlltool` route can instead turn it into a base relocation
at a function entry, corrupting instructions when the DLL is rebased. This
route is not accepted for such DLLs even if linking succeeds.

Use the default internal Win64 linker, or select it explicitly with `-Xi`.
This limitation is specific to the external GNU DLL route; it does not extend
to the default internal route or to externally linked executables.

## Qualification environment exceptions

These failures measure the lab's network, not compiled code.

- `mormot2tests` of the MoonORMot line (MM gate
  `qualification/suite/scripts/mm/run_mormot_mm_gate.sh`, `runner.py mormot`),
  method `DNS and LDAP`: with Internet access the 2024 test resolves
  `synopse.info` and `blog.synopse.info` and reverse-resolves the answer, and
  expects the records of that time (`62.210.254.173`,
  `62-210-254-173.rev.poneytelecom.eu`). The public records have changed since,
  so exactly those three assertions (`dns1`, `dns2`, `rev`) fail. The MM gate
  accepts `TNetworkProtocols` only when this method is the one failing method
  of the class, with exactly 3 failures and no exception; `runner.py mormot`
  classifies it as environment together with the other methods named in
  [TESTS.md](../qualification/suite/docs/TESTS.md#mormot).
