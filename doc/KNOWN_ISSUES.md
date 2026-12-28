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

## JSON writer and reader boundaries

- Use `WriteRawValue('[1]')` to supply a complete value after a property name.
  `TJsonTextWriter.WriteRaw` only emits a fragment. As in Delphi, ending the
  object while it still expects a value appends `null` and may invalidate the
  concatenated text.
- Keep the input root and every open ancestor alive throughout an object
  traversal. A removed or renamed pending property stops the reader.
  Rewind before reading the modified tree. Do not fill a pending property
  manually and then supply another value through the writer. Moon raises
  a writer exception to preserve the external value where Delphi replaces it.
  Selecting an existing pair explicitly as `Container` allows a replacement.
  An identical empty pair recreated at the original address cannot be
  distinguished from the original by pointer and name.

## Overloads with distinct array element types

Given `TNew = type Integer`, two ordinary methods overloaded on
`TArray<Integer>` and `TArray<TNew>` can select the first declaration for
an argument of the second type. Adding a generic overload can select that
overload instead. Use separate method names when these arrays need different
handling. This also affects builds that reuse compiled units.

## Exact compile-time limitations

Loading a separately compiled unit can fail if an exported inline body
contains a typed `on E: EAbort do` handler. Build [CrossUnit](../qualification/suite/tests/known/typed-handler-ppu/CrossUnit.pas)
first, then build [CrossCaller](../qualification/suite/tests/known/typed-handler-ppu/CrossCaller.dpr)
with the PPU on the unit path and the source of the unit outside that path.
The failure occurs while loading the unit, even if the procedure is unused.
Remove `inline` from that procedure and rebuild the unit. A plain `except`
inside the unit and a typed handler in the consumer are different cases.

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

- **Non-inlined value parameters with Initialize and Finalize but no Assign.**
  An ordinary call can skip the user initializer for the parameter yet
  execute its finalizer. In the [counterexample](../qualification/suite/tests/known/plain_parameter.dpr)
  Delphi 12.2 reports `init=1 final=0 body=0` because initialization raises.
  MoonCompiler reports `init=0 final=1 body=1`. A change to parameter passing
  must cover both sides of the call, including separately compiled units.
  A read of an inline argument now constructs the copy, even for a local
  variable. For an unused inline argument, an existing global slot may still
  trigger the initializer where an unused local does not. Avoid depending on
  construction of unused parameters. Use a const reference for read-only access.

- **Cleanup order on a finalizer failure.** Do not depend on the order of
  user callbacks for different parameters when one finalizer throws.
  In an inline call with parameters A, B and C, normal cleanup visits C, B, A.
  A failure in C can give C, A, B. All three copies are retired. This is
  separate from the order of the elements inside an array.

- **A raising record finalizer can interrupt cleanup of another parameter.**
  With a custom `Assign` record and a writable by-value `UnicodeString` in
  the same call, a user exception from `Finalize` can prevent release of the
  separate string if the record is cleaned up first. The record's own field
  is released. The [standalone reproducer](../qualification/suite/tests/known/mixed_raising_finalize.pas)
  exercises one order with inlining and its reverse without it. The
  replacement string's reference count reaches 2, 3 and 4 instead of staying
  at 1. Keep finalizers non-throwing. Report errors from explicit operations
  before cleanup.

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
and repetitions. Parentheses around the whole sum, ranges and set variables
use set semantics. Even a final set variable S in `[3, 1] + [2, 1] + S`
changes how the first two lists are interpreted. See the
[iteration test](../RTL-test/semantic/ordinal_iteration_semantic.dpr).

For inferred loop variables, mixed integer types and computed operands can
still select a different overload. For example, with Byte variables A and B,
Delphi infers Byte in `for var N in [A, B and 2]` and MoonCompiler infers
Integer. For A = 3 and B = 7 both visit 3 and 2, but an overloaded
`Pick(N)` with Byte and Integer parameters can run a different function
on both iterations. With a previously declared `N: Byte` both compilers
select the Byte overload.

### Signed division overflow on Linux x86-64

For variable operands `Low(Int64) div -1` with checks off, the quotient
cannot fit in Int64. The Linux RTL can report `EDivByZero` where both
Win64 compilers report `EIntOverflow`. Check the operands before division
if the caller needs to distinguish the two failures. The
[division test](../RTL-test/semantic/ordinal_checked_consumers_semantic.dpr)
also requires an actual zero divisor to raise `EDivByZero`.

### Mixed signed and unsigned arithmetic

See the [integer rules and regression tests](INTEGER_EXPRESSIONS.md)
for the changes in 2.6.11. Delphi 12.2 Win64 can change the outcome
when an equivalent expression is written differently. MoonCompiler
keeps the following distinctions.

- With overflow checks enabled, `U: UInt64 = 5`, `I: Integer = -1` and
  `D: Int64 = -1`, both `D < (U + I)` and `(U + I) > D` raise
  `EIntOverflow`. Delphi can return True for the first and raise for the
  second. An explicit `UInt64(U + I)` compared with a negative signed
  bound can skip the addition. Delphi can also vary between a direct
  branch and a materialized Boolean when the bound is `Succ(D)`.
- For an overflowing subtraction, `(U - I) and 0` and `(U - I) or -1`
  still check the subtraction. Delphi can omit the check with a constant
  mask and raise with a variable holding the same mask. See the
  [branch cases](../RTL-test/semantic/ordinal_branch_boundaries_semantic.dpr).
- For `P: Cardinal = 512` and `B: Boolean = False`, `P or not Ord(B)`
  is the signed value −1. Its remainder after division by 256 is −1.
  Delphi can return 255 for `mod 256` and −1 for `mod Divisor` when
  `Divisor = 256`. A checked assignment of −1 to Byte raises `ERangeError`.
  Use `and 255` to request a low byte.
- With `F: ByteBool = True`, `not (not 255 and Ord(F))` produces
  the byte 255. Delphi can widen this to −1 even though division by 3
  gives 85. Similarly, `Ord(F) or not Low(Cardinal)` produces 4294967295.
  Delphi can store −1 in an Int64 while comparing the expression as
  nonnegative. Store the mask in a variable of the intended width first.
  The same issue applies to an outer `not` after a mask has reduced the
  operand to zero. MoonCompiler complements the chosen operand width.
  For example, `not ((not 256 and Ord(F)) and Word(256))` is 65535,
  while Delphi can pass −1 to an Int64 parameter.
- With `W: Word = 65535`, `Int64(W * W div Integer(1))` gives −131071.
  In the [evaluation test](../RTL-test/semantic/ordinal_evaluation_semantic.dpr)
  Delphi can give 4294836225 with optimization on. `Int64(W * W div 1)`
  uses an untyped divisor and gives 4294836225 in MoonCompiler too.

Separate calls into statements when their order is part of the algorithm.
A checked expression containing indexing and side effects can observe
changes made between calls. In particular, replacing or clearing an array
while another operand uses its index can cause a range check at the read.

The following older cases still require an explicit choice of type.

- The two-argument rule for shifts and `not` does not generalize to
  three or more supplied arguments, even if the third argument just
  repeats a default. With overloads taking four Int64 values or
  four UInt64 values, `P(U, U, S, (U + I) shl 1)` can be ambiguous, and
  `P(U, U, S, U + I)` can select UInt64. For `U: UInt64`, `S: Int64`
  and `I: Integer`, Delphi selects Int64 in both calls. Convert all four
  values to the intended type.
- Overloads mixing widths or distinct integer types can still disagree
  about folded constants. For `P(Int64, Int64)` and `P(UInt64, Integer)`,
  `P(Abs(UInt64(1)), I)` with `I: Integer` selects the first overload.
  Delphi 12.2 Win64 and SDK 2.6.10 select the second. Use
  `P(UInt64(Abs(UInt64(1))), I)` to select the second on both compilers.
  This choice can also narrow a different argument. For example, with
  `P(Int64, Integer)` and `P(Integer, UInt64)`, the call
  `P(Abs(UInt64(1)), S)` can pass 1 instead of 1099511627777 for
  `S: Int64` or raise `ERangeError` before entering the function.
  Use `P(Integer(Abs(UInt64(1))), S)` to select the second overload
  while retaining the implicit range check on S with range checks enabled.
  With `P(Int64, UInt64)` and `P(UInt64, Int64)`, MoonCompiler can accept
  `P(High(Int64), Abs(UInt64(1)))` where Delphi reports ambiguity.
- With `P(Int64, UInt64, Integer)` and `P(UInt64, Int64, Integer)`,
  `P(Int64(1), S, S)` with `S: Int64` remains ambiguous. Delphi selects
  the first overload and checks the conversion of the second argument
  when range checks are enabled. Specify the intended parameter types
  after validating the values.
- If a descendant redeclares only the narrower overload, the compiler
  can prefer it to a wider inherited method. With the pair
  `P(Int64, Integer)` and `P(Cardinal, UInt64)`, a descendant redeclaring
  the first can receive 1 for the second argument of `P(UInt64(1), S)`
  when `S: Int64` is 4294967297 and range checks are off. Use
  `P(Cardinal(1), UInt64(S))` after checking that S is nonnegative.
- MoonCompiler retains the width of a 64-bit integer passed to `Ord`.
  Delphi 12.2 Win64 returns a signed 32-bit Integer. For example,
  `Ord(Int64(1) shl 40)` can give 1099511627776 instead of zero.
  Use `Integer(S)` for the low 32 bits or pass `S` directly for all 64.
  A large `Ord` constant can trigger a range diagnostic when passed
  to an Int64 parameter with range checks enabled. Convert the original
  operand before using it in an expression.
  String lengths and positions also have different widths. Convert
  `Length(Text)`, `High(Text)` or `Pos(Sub, Text)` to the intended type
  before passing the result to competing 32-bit and 64-bit overloads.
- A signed Int64 result of a function with parameters can have the
  same representation as an RTL SizeInt result. With `P(Integer, Int64)`
  and `P(UInt64, Integer)`, `P(UInt64(1), Source(S))` can narrow the
  result of `Source(V: Int64): Int64`. This also affects
  `StrToInt64(Text)` and custom Int64 properties of string helpers.
  For example, 4294967297 can arrive as 1 or raise `ERangeError`.
  Store the result in `J: Int64` first. If a third
  `P(Variant, Variant)` overload is present, the
  variable alone does not help. Use `P(Integer(1), Int64(J))`.
- On 64-bit targets the declared results of `TBits.Size`, `TBits.OpenBit`,
  `TObject.InstanceSize`, `TObject.GetHashCode`, `TValue.DataSize` and
  `TRttiArrayType.TotalElementCount` are wider than in Delphi 12.2 Win64.
  For example, with `P(UInt64, Integer)` and `P(Integer, Int64)`,
  `P(UInt64(1), Bits.Size)` now selects the second overload, even for a
  size of 64. Delphi and earlier MoonCompiler releases select the first.
  If the value fits and a 32-bit parameter is intended, use
  `P(UInt64(1), Integer(Bits.Size))`.
- With range checks enabled Delphi 12.2 Win64 can raise `ERangeError`
  for `Pred(T)` near the top of a distinct UInt64 type, even when the
  predecessor is representable. MoonCompiler returns that predecessor.
  For `T > 0`, use `T - 1` for the same value on both compilers.
- For `TTick = type UInt64`, with overflow checks off, the wrapped
  difference of two ticks can select a signed overload. For example,
  with `A = 100` and `B = 240`, `Max(A - B, Int64(100))` gives 100
  while Delphi compares the wrapped unsigned value. For a signed
  difference between ticks in the Int64 range, subtract `Int64(B)`
  from `Int64(A)`. For unsigned wraparound, pass both values as UInt64.
- With `N: Word = 65535` and `W: WordBool = True`, the expression
  `((N div 4) or Ord(W)) div 3` gives 0 instead of Delphi's 1431655765.
  Use `(Cardinal(N div 4) or Cardinal(Integer(Ord(W)))) div 3` to request
  unsigned division explicitly.

### Checked subtraction from a literal zero

With `{$Q+}{$R-}`, assigning `Cardinal(0) - U` to Int64 can yield
4294967295 for a Cardinal or Word variable holding 1. Delphi 12.2 Win64
raises EIntOverflow. Check for underflow explicitly when the left
operand is a literal. The [late constant test](../RTL-test/semantic/checked_late_constants_semantic.dpr)
covers the separate case where the left operand becomes zero during optimization.

### Comparing a raw Boolean byte with True

If byte 255 is copied directly into a Boolean variable B, MoonCompiler
can simplify `B = True` to B. With normal Boolean values 0 and 1 the
results agree. Bytes outside that range can change a branch or the
numeric value of a comparison, even when the branch agrees.

| Expression with byte 255 in B | Delphi 12.2 Win64 | MoonCompiler Win64 |
|---|---|---|
| `if B then` | taken | taken |
| `if B = True then` | skipped | taken |
| `if B = T then` with Boolean variable T set to True | skipped | skipped |
| `Ord(B = True)` | 0 | 255 |
| `Ord(B <> False)` | 1 | 255 |

Read external data into a Byte first. If the format defines any nonzero
byte as true, use `B := X <> 0`. For a format restricted to 0 and 1,
reject other bytes before assignment.
An explicit `Boolean(X)` cast of a Byte can preserve all eight bits.
See the
[compiler paths](INTEGER_EXPRESSIONS.md#tracing-a-change-through-the-compiler).

This also affects arithmetic on invalid Boolean representations. After
copying bytes 255 and 0 directly into two Boolean variables B and T,
`Succ(Ord(B) or Ord(T))` gives 256 here and 0 in Delphi 12.2 Win64.
The previous compiler happened to wrap the result back to zero with
checks disabled. Use Byte for raw data. Direct `Succ(Ord(B))` on 255
gives 256 in both compilers.

For a WordBool W, `SizeOf((W <> False))` is 2 here and 1 in Delphi.
The truth value agrees. Use an explicit Boolean destination for a
one-byte field. See the [Boolean test](../RTL-test/semantic/cbool_ord_domain_semantic.dpr).

### Pred and Succ on restricted subranges

With range checks on, `Pred(K)` for a variable of type `0..7` holding
zero raises `ERangeError`. Delphi 12.2 Win64 promotes the operand to
Integer and returns −1. Use `Pred(Integer(K))` when crossing the lower
bound is intentional. The promotion in current sources covers full-width
Byte, ShortInt, Word and SmallInt operands, leaving restricted subranges
and enumerations checked against their declared bounds.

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
