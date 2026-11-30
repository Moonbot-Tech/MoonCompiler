# Allocation failure and pending-reason regressions

Run against an explicit compiler, its matching complete RTL configuration, and
the exact bundled MM source. The runner copies the source into a new output
directory, replaces only its MM pin in a private config, and leaves the supplied
compiler/config/source untouched. It refuses an existing output directory.

```text
python qualification/memory-manager/mm_failure_gate.py --compiler /path/to/ppcx64 --config /path/to/moon-base.cfg --mm runtime/mm/mormot.core.fpcx64mm.pas --out /new/directory --group all
```

Groups:

- `compact` (Win64 and Linux): allocate before activation, reallocate and
  free from another thread, drain queued small/medium blocks, preserve live
  payloads between holes, and reuse storage through zeroed allocations.
  Linux also queries the kernel for the residency of a touched page between
  two live neighbors. The separate allocator diagnostic fixture verifies the
  idle release of a queued internal pool through its actual medium owner.
  The same executable's `off` run leaves both deferred lists unlocked for
  nine seconds and checks their contents, live payloads and standby count.
  The snapshot probe pauses each type of deferred list between detachment
  and physical release. A concurrent detailed scan must report the same live
  capacities as the scan at the end of the drain.

- `oom`: uninstrumented raw/managed contract, then OS-boundary failures on
  product and NOMREMAP. Linux also checks NOSFRAME and RBX/R14 across actual
  exception propagation. Failed realloc must preserve pointer, data, capacity
  and large-list membership; failed commit must release its new reservation.
- `ownership` (Windows): a second native thread attempts the medium lock at
  the nil-return boundary between the refill helper and its caller. It must
  fail to acquire: only the caller unlocks a returning allocation failure.
  The helper unlocks only before a nonreturning OOM raise.
- `handoff` (Windows): force one deferred free, pause a different free at its
  pending continuation, then consume the queue before resuming it. Both a
  hot single-block pool and a still-live multi-member pool are checked. A
  pending reason must not be reclassified as an empty-pool handoff.
- `all`: all groups supported on the current platform.

Fault/observer/barrier code exists solely in private test copies. There are no
fault controls or per-operation counters in the shipped allocator. These
instrumented binaries are semantic oracles, not performance measurements.
The runner records commands, source/executable hashes and every fresh-process
outcome in `results.json`; build logs remain beside each fixture. A timeout,
unexpected exception or missing success marker fails the gate.

The profile matrix and linked layout checks run separately in
`mm_profile_matrix.py` and `mm_layout_gate.py`. With the default policy, idle
deferred frees can remain queued until later allocator work processes them.

## Compact off

On 30 November 2026 the pre-Compact MM (`7cce19e1e` in MoonCompiler)
and the allocator shipped in 2.6.7 were compiled with the same 2.6.6 SDK per OS.
The comparison includes instruction bytes, branch displacements, relocation
targets and the installed memory-manager callback table. Build `mm_probe.dpr`
twice with the product config, `-B -O3 -CX`, separate `-FU` and `-FE`
directories and `--pinned-unit=mormot.core.fpcx64mm=<source>`. Then run

```sh
python compare_compact_off.py old/mormot.core.fpcx64mm.o new/mormot.core.fpcx64mm.o
```

The six allocation, resize, release and size entry points matched, including
their slow entries on Win64. Of the original MM code sections, 64/71 matched
on Win64 and 60/66 on Linux. The other sections belong to these routines:

- `InitializeMemoryManager` computes the same refill parameters. A private
  probe compared every small-block slot's size, refill limits, group bitmap
  and backing owner, the size lookup and initial standby count with the old
  build. All 2,212 output rows matched on each OS.
- `TryAllocMediumPrefetch`, `SampleMediumStandby`, `ScanMediumFragmentation`
  and `FreeMediumPool` distinguish a reserved tag from a live mapping.
  Every legal default slot is either zero or a page-aligned mapping address.
  The old and new comparisons choose the same branch in both cases. Only
  `CompactDisablePrefetch`, called by the maintenance thread, writes the tag.
- `CurrentHeapFragmentationStatus` checks for active maintenance when a full
  scan is requested. Its Win64 cleanup handler also releases the scan lock.

In the default nine-second probe, Windows reported one thread in all 61
samples. A Linux process trace recorded zero `clone`, `clone3`, `madvise`
or `timerfd_create` calls. Both platforms passed the linked-code layout gate
and 21 MM profiles at both `-O3` and `-O-`. In the linked probes the
original allocator data symbols retained their cache-line offsets. The small
and medium arenas and large-block lock still started on 64-byte boundaries.

The timing and file-size measurements below preceded the full-snapshot
serialization change. On Hel1 a single-threaded probe ran the allocation loop of `mm_probe.dpr`
for 1,000 rounds, pinned to one core. A hardware counter covered only that
loop. The median of five runs was **78,999,268 user instructions** with
either MM. Branch medians differed by one in 15.92 million. A separate
eight-thread test completed 122.88 million allocation/free operations per
process. An initial Linux comparison gave median wall times of 1.435 and
1.459 seconds. In 12 balanced three-way repeats on eight fixed cores with
fixed address layout, the median paired difference was +0.26% for the new
binary and −0.21% for a second run of the original binary. Individual pairs
varied by up to 11%, including runs of the identical executable.

The unit finalizer reads the worker handle once even when Compact is off.
In the stripped, smartlinked contention probe, an optional runtime call
increased the executable by 3,072 bytes on Windows and 4,096 on Linux.
When the application omitted the call entirely, the file grew by 512 bytes
on Windows and retained the same size on Linux. These figures include
file alignment and apply to this executable.
