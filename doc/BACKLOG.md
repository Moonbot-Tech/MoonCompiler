# Backlog

This list describes possible follow-up work and the contracts it must preserve.
Current observable compatibility boundaries are recorded in
[Known Deviations](KNOWN_ISSUES.md); delivered improvements are described in the
[second-release notes](RELEASE_NOTES.md).

## Separately compiled inline handlers

- Restore the handler type and its exception variable scope together when
  importing an inline body from a PPU. Check the build with a source-less
  provider, an unused import, a named exception and nested handlers. The
  [reproducer](../qualification/suite/tests/known/typed-handler-ppu/CrossUnit.pas)
  needs no managed records. Keep the existing PPU format or explicitly
  account for producer and consumer versioning.

## Value parameters without Assign

- Account for user Initialize and Finalize independently of Assign when
  selecting the ordinary calling convention. Check register and indirect
  arguments, callers and callees compiled separately, cleanup on failure,
  and equivalence with inline calls. See the [reproducer](../qualification/suite/tests/known/plain_parameter.dpr).

## Additional application compatibility checks

- Keep the [integer regression tests](INTEGER_EXPRESSIONS.md) for Boolean
  masks, mixed arithmetic, unsigned distances and checks during inlining.
  Record new [compatibility differences](KNOWN_ISSUES.md#mixed-signed-and-unsigned-arithmetic)
  with the input, result type, value, branch, side effects and compiler flags.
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

With the default policy, queued small frees wait for subsequent allocator work.
[Startup Compact](MEMORY_MANAGER.md#opt-in-compaction-on-win64-and-linux-x86-64)
adds a background sweep. It skips busy arenas and retries later. Neither policy
bounds the queue under sustained contention on one size class. A further repair
needs a completion or backpressure policy measured against allocation latency,
contention and retained memory. Compare both policies with the same live set
and distinguish the idle period from continued allocation traffic.

## Address hoisting in loops with writes

The current static-address hoist is restricted to read-only inner loops. A
broader rule must account for aliasing, useful memory operations, register
pressure, short trips and executed padding. Its acceptance matrix must include
both aliasing and nonaliasing buffers at controlled placements. Removing one
address instruction does not by itself establish a profitable general rule.
