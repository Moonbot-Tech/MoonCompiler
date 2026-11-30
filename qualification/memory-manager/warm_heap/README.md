# Returning free pages on a warm Linux heap

A long-running MoonBot on Linux x86-64 used **478.09 MB** of anonymous RAM
plus swap. Its small and medium allocator pools held **431.21 MB**, of which
**51.68 MB** was free space or allocator overhead on backed pages. This
test replays that heap using the bundled allocator. All figures use decimal MB.

| Measurement on the same layout | Default | Compact |
|---|---:|---:|
| Pool backing before the test | 431.21 MB | 431.21 MB |
| Pool backing after an idle maintenance interval | 431.21 MB | 390.36 MB |
| Overhead at that checkpoint | 51.68 MB | 10.83 MB |
| Overhead after eight threads reused the heap | 55.89–55.99 MB | 18.64–19.14 MB |
| p95 time per 64 allocations/frees during reuse | 5.7–6.1 µs | 5.7–5.8 µs |

The 40.85 MB difference is physical memory returned by the running allocator.
About 7.69 MB of the remaining overhead shares pages with live allocations.
Those bytes cannot be returned as whole pages while preserving the live addresses.
On 30 November 2026 the four Hel1 runs completed 1.22–1.32 billion
allocation/free operations each. During reuse, the overhead column counts
pool backing above the original backed live bytes. The original live
allocations stay in place throughout.

In a separate full-application comparison, both runs processed 854 markets,
937 strategies and 4,080,008 history slots from the same inputs. Freshly
started processes used 327.60–327.71 MB by default and 326.60–326.64 MB
with Compact. Only 3.87–3.98 MB of allocator overhead had accumulated by
then. The 40.85 MB figure applies to the warm allocation history above.
The production process provided the input snapshot and continued running
with its installed SDK.

## Reproduce

The Linux memory-manager qualification runs this check. To run it separately
from the repository root with a product SDK and 4 KiB pages, use

```sh
python3 qualification/memory-manager/warm_heap/check.py \
  --compiler /path/to/sdk/bin/ppcx64 --config /path/to/sdk/etc/moon-base.cfg
```

The compressed fixture contains relative allocation sizes and positions,
size classes, free-slot maps and backed-page maps from 361 medium pools,
including 2,129 small pools, plus 22 standby mappings. Live application bytes
are replaced by test patterns. Resident and swapped pages from the capture
are both materialized in the replay. The reader verifies the captured backing
byte count before comparing policies.

Each of four processes starts with the same layout. Two enable Compact and
two serve as controls. The driver reads Linux `smaps` for the owned mappings
and records `RssAnon + VmSwap` for the whole process. After the idle sample,
eight threads allocate, write and free blocks for at least ten seconds.
The test checks that maintenance ran during this phase, verifies every
original live payload at its original address, and checks the allocator's
live byte counts. It requires at most 20 MB of idle overhead and at least
30 MB saved after concurrent reuse. CPU and batch latency are recorded
alongside the operation count.

The test adds setup and sampling code to a private copy of the allocator.
The harness uses a separate heap for I/O and thread management. The measured
blocks use the product allocation, free and background reclamation paths.
