# Fragment

`Fragment` preserves a stateful allocation-history workload from a loaded
network application. It is an MM qualification workload, not a normal CPU
benchmark: its purpose is to compare live object bytes with memory retained by
allocator pools while realistic JSON, gzip, order-book, and cross-thread
allocation traffic is running.

The replay keeps both a whole workload and independent correctness checks. At
every epoch it verifies the expected live object count and byte total, checks
the first and last byte of every retained allocation, and finishes with a
stable application-level digest of the parsed market data. A result is useful
only when these semantic checks agree.

## Current status

The source and allocator scanner are preserved here, but the workload is not
registered in the release matrix yet. One piece is intentionally still
pending:

1. The two original event streams are about 237 MB each and are not committed.
   They need a compact deterministic replacement that retains the relevant
   allocation-size and lifetime distributions.
The public light snapshot reports already-maintained small/large counters and
all memory held from the OS without taking allocator locks or adding writes to
allocation paths. The explicit heavy snapshot pauses and walks the allocator
arenas to split active capacity into live small/medium blocks, reusable holes,
small-pool slack, unfed tails, standby pools, and the largest free block.
`Fragment` records the overlapping views side by side. They may differ briefly
under concurrent allocation: the heavy scan is a paused consistent snapshot,
while the light counters intentionally remain lock-free.

## Evidence from the full capture

Three Win64 runs before and after the allocator change produced the same
semantic endpoint: 3,692 symbols, signature `1304581783522889589`, and 891,744
live replay objects occupying 443,608,322 requested bytes. Each value below is
the median final sample from three runs because exact pool topology varies with
thread scheduling.

| Metric | Before compact backing arenas | Current MM | Change | Saved Delphi baseline |
|---|---:|---:|---:|---:|
| Active medium reserved | 550,502,400 bytes | 545,259,520 bytes | -0.95% | 474,474,848 bytes |
| Reusable medium holes | 18,346,480 bytes | 16,168,832 bytes | -11.87% | 23,405,320 bytes |
| Unfed arena tails | 43,153,840 bytes | 40,011,776 bytes | -7.28% | not separated |
| Standby/prefetch reserve | 112,721,920 bytes | 9,175,040 bytes | -91.86% | no comparable counter |
| Unused capacity including standby | 180,690,944 bytes | 71,852,496 bytes | -60.23% | not compared |
| Total memory held from the OS | 1,075,970,048 bytes | 965,869,568 bytes | -10.23% | no comparable counter |

The `compact`, `serial`, and `no-bursts` controls still left 9.48-12.10% unused
capacity in active MoonCompiler pools, versus 1.38-4.78% in the corresponding
saved Delphi controls. This rules out a single JSON document or only the
cross-thread interleaving as the entire explanation.

The main avoidable cost was not live objects or reusable holes. The original
`MOONSHARD` mapping used 127 backing medium owners; 86 of them retained a
1.25 MiB prefetch mapping in the final replay state. `MOONSHARD` has 44 real
small classes and 32 front-end shards. The current layout uses 45 backing
owners: the smallest count that keeps all 44 classes in one shard distinct. The
existing unused-slot skip after the base row followed by the coprime 45/64
stride also keeps one class distinct across all 32 shards. This sharply reduces
unused standby mappings.

Different `(shard, class)` pairs can share one backing owner in the compact
layout. The change is therefore a product-profile memory/parallelism trade-off,
not a globally collision-free remapping. A coordinated diagonal synthetic
workload can favor 127 owners, so a possible upstream compact profile remains a
separate research item; the release claim here is limited to the measured
`Fragment` result and the qualification workloads below.

The three current runs had the same application digest as the three preceding
runs. Median elapsed time was 16.02 seconds versus 16.20 seconds before the
change; this is treated as no slowdown, not as a claimed speedup. A focused
Linux comparison of the concurrent ownership/realloc workload also had the
same 2.41-second median. The current allocator additionally passed its physical
status check, hot-pool lifecycle, randomized concurrent chaos, 12 million
shadow-model fuzz operations, cross-thread ownership cases, and a 30-second
saturation run.

The complete workload ran about 1.39 times faster under MoonCompiler than the
saved Delphi executable, but that number includes compiler, RTL, JSON, gzip,
and MM effects. It is not an isolated allocator-speed claim.

## Startup Compact policy

Build the current `Fragment` and run the same executable four times in ABBA
order with the original seed-17 data directory:

```text
python compare_mm.py <Fragment executable> <capture directory>
```

The workload is `baseline` in all runs. Only the two middle processes call
`mormot.core.fpcx64mm.Compact` at startup (`--compact-mm`). The older workload
argument `compact` selects a different JSON document. The sampler records OS
memory during replay and at checkpoints. At the warm checkpoint it holds
891,744 allocations (443,608,322 requested bytes) for nine seconds, then
releases them and samples again before and after a second nine-second hold.
The process peak is sampled every 25 ms.

On 30 November 2026, SDK 2.6.6 with the candidate allocator produced 3,692
symbols, signature `1304581783522889589` and book checksum
`9854632281623664617` in every run. Figures are medians of two processes per
policy. Windows ran on a Ryzen 7 5800X and Linux on Hel1 (Xeon W-2295).
Each pair below reads **default → Compact**. Memory is in MiB.

| State | Linux anonymous RAM + swap | Windows private commit | Windows working set |
|---|---:|---:|---:|
| Startup | 1.8 → 1.7 | 64.5 → 32.2 | 10.0 → 10.0 |
| Peak during replay | 928.1 → 926.4 | 980.3 → 975.7 | 925.8 → 921.7 |
| Warm, immediately | 876.6 → 870.5 | 910.5 → 905.2 | 873.4 → 867.1 |
| Warm, nine seconds later | 876.6 → 842.6 | 910.5 → 897.6 | 873.4 → 846.1 |
| Immediately after drain | 468.4 → 435.2 | 501.3 → 472.1 | 474.1 → 441.4 |
| Nine seconds after drain | 468.4 → 395.3 | 501.3 → 433.3 | 474.1 → 402.1 |

| Active replay | Linux | Windows |
|---|---:|---:|
| Process CPU, seconds | 32.08 → 32.82 | 16.30 → 16.99 |
| Complete epoch p95, ms | 245.95 → 251.72 | 137.43 → 139.78 |
| Complete epoch p99, ms | 250.14 → 255.58 | 145.19 → 148.05 |

The eight-thread [contention probe](../../../../memory-manager/compact_contention.dpr)
times 64 mixed small/medium operations per sample. Run it without arguments
and with `--compact`. Linux p95 was 7.8–8.2 µs by default and 8.2–8.5 µs with
Compact. Windows measured 3.1–3.5 and 3.2–3.3 µs respectively. A prototype
with eight backing owners for small pools reached roughly 15–17 µs on Linux.
Keeping the existing owners and reducing refill sizes cut small-pool slack
in a separate 24-worker sparse allocation test from 20–21 MiB to about 7 MiB.
That figure measures allocator capacity. The OS measurements are in the table.

A separate offline Linux application run used the MoonBot checkout at
`6293100`, its HyperLiquid application fixture, and the real Binance market
parser with a captured exchange-info response. Sixteen updates retained 742
markets. All four runs passed the order and report checks in an isolated
network namespace. Warm anonymous RAM + swap was **101.0 → 100.4 MiB**;
sampled peak was **137.0 → 136.5 MiB**. Concentrating allocations into four
front-end arenas in a prototype reduced the unissued medium tails by about
13 MiB on this scenario, with virtually the same warm physical footprint.
The separate live N2 observation of 57.8 MB has a different allocation history.
The [warm-heap check](../../../../memory-manager/warm_heap/README.md) reproduces
the physical layout of a long-running bot with 51.68 MB of allocator overhead.

## Provenance

The original stand is `MoonBot/src/Test/MemDiag/FragmentationBench`. The checked
in source keeps the production-shaped parser, compression routines, order-book
buffers, allocation scheduler, and replay format while replacing the large
MoonBot helper unit with the three JSON helpers actually used by this workload.
