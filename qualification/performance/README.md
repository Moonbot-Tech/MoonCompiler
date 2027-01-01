# Performance qualification v2

Pulse must explain how generated programs changed: useful work that became
cheaper, work that became more expensive, and the importance of any trade-off.
Start with the [purpose of Pulse](../../doc/PERFORMANCE_QUALIFICATION.md#the-question-pulse-must-answer).
Case counts are not a product verdict. `Move(X,X,N)` is no longer a performance
case; its accepted cost buys the ordinary copy path an omitted equality check.

Mostly sleeping threads require both useful-work CPU and event response time.
Use the [order-worker program](threads/README.md#order-worker-cpu-and-response-time)
for that question; its paced waits are deliberately outside adaptive throughput
calibration. `clocks` covers the component paths inside the regular Pulse runner.

One release comparison: `python qualification/performance/tools/pulse_both.py --config <hosts.json>`
(host settings: `tools/pulse_both.example.json`). `REPORT.md` contains the top 10
useful gains, top 10 practical regressions/TODO, accepted trade-offs and numerical
open risks. Every case remains in `CASES.md`. The default plan uses 12 fresh pairs
with equal work; controls and isolated codegen probes do not fill the release top.
Selected gains and losses then receive an independent 12-pair confirmation
inside the same invocation. Unreproduced effects stay visible as open risks.
One machine alone: `python3 qualification/performance/tools/pulse_full.py
--baseline-toolchain <A> --candidate-toolchain <B> --output <dir>`, minutes on a
free machine; how long on each of our machines and what Pulse needs from the
machine are in [the qualification doc](../../doc/PERFORMANCE_QUALIFICATION.md#the-question-pulse-must-answer).

Pulse builds Moon programs with the selected toolchain's complete `fpc.cfg`
and `RELEASE` defined. `moon-base.cfg` alone does not select the application's
language or Release profile. For old toolchains without `moon-base.cfg`,
`tools/pulse_legacy_release.cfg` supplies the options of the September 6
release's build driver, after its template config. Both configuration inputs
are included in the recorded identity.

Pulse uses the **application Release default** on Windows, Linux and macOS.
After the SDK options, [pulse_minmax.cfg](tools/pulse_minmax.cfg) requests
`-OoMINMAXSTORE` on both sides when supported, as in MoonBot, Arbitrage and
MoonBacktest. Its hash is recorded with the build. The switch permits writing
back an unchanged value on a skipped Min/Max update. A standalone comparison
can override it with `--moon-extra-option=-OoNOMINMAXSTORE` on supporting SDKs.
The [compiler default](../../doc/OPTIMIZER.md#conditional-minmax-stores)
preserves conditional writes to exposed memory.

`test_pulse_profile.py` checks the effective language, Unicode, namespace,
defines and runtime checks with a real compiler when `PULSE_TEST_TOOLCHAIN`
names an installed toolchain. `PULSE_TEST_MM_SOURCE` optionally selects its
matching allocator source. Deliberately wrong defines, I/O checks and
assertions must still fail that program.

The architecture, mandatory diversity axes, and measurement methodology are
described in
[`../../doc/PERFORMANCE_QUALIFICATION.md`](../../doc/PERFORMANCE_QUALIFICATION.md).

The standalone `tools/qualify_measurement_method.py` requires
`--control-toolchain <frozen toolchain> --control-mm-source <its allocator source>`.
The allocator must agree with that toolchain's configured unit pin. Its work64/work66
control, also used by `pulse_full.py`, changes exactly one decoded counter instruction
in each of the four small statistical functions; image size and all other bytes stay
identical. These control builds retain symbols explicitly. Binutils `objdump` and
`nm` are required, as for the placement checks.

The current result is published in [`CURRENT_RESULTS.md`](CURRENT_RESULTS.md),
and deliberately deferred improvements are in
[`../../doc/BACKLOG.md`](../../doc/BACKLOG.md).

## Current state

Two standalone programs model filter and EMA workloads on generated station data.
Select `--programs strategy-filters,ema-filters` to run their twelve scenarios.
[Workloads and units of measurement](strategy-filters/README.md).

The [thread and clock programs](threads/README.md) also cover mostly waiting
workers: 92 periodic event waiters, clock reads and main-thread log delivery.
Use `tools/pulse_wakeups.py` for that paced workload; it reports process CPU
and actual wake counts rather than treating sleeping wall time as throughput.
The `clocks` family runs through the ordinary Pulse entry points.

Pulse consists of independent programs across compiler, RTL, MM, and workload
layers. `local-pressure` measures the cost of calling a procedure with
0/100/300 separately named unmanaged and managed locals. These are not arrays:
the generator deliberately creates separate symbols to measure the actual stack
frame and the compiler's init/final code.

The RTL IntToStr, FloatToStr, Str, and numeric Format cases repeat a fixed block of
32 inputs per calibrated iteration and report 32 operations per iteration.
Calibration changes only the number of whole blocks, so the argument and
digit-count distribution stays identical across measured systems.

The separate `dictionary` program checks `TDictionary<TKey,TValue>` scaling at
100 and 10,000 elements. The matrix includes `UInt64 -> UInt64`,
`UnicodeString -> UInt64`, and `UInt64 -> UnicodeString`; each type separately
measures growing build, build with preset capacity, mixed hit/miss lookup, and
remove/reinsert churn. The broader `rtl-collections` retains independent cases
for collisions, custom comparer, enumeration, and the remaining containers.

The separate `mormot-json` program measures the actual JSON API of the bundled
established product mORMot from one source for Delphi 12.2, Moon with the
bundled MM, and Moon with the standard FPC MM. It generates JSON outside the
measured section and separately checks record, `TDocVariant`, and object
load/round-trip on small, medium, and large documents. The `json` group remains
low level: `byte-scan-*` is only byte traversal, while `parse-*` is an in-house
teaching parser; these results are not presented as mORMot speed.

The `zlib` program compresses on the product's paths through `System.ZLib`, as
MoonBot calls it: a MoonStreamer trade packet (raw deflate through
`TZCompressionStream` and back through `TZDecompressionStream` with
`CopyFrom(Z, 0)`), the 1 MB candle blob of MoonProto (zlib format), the market
history at the fastest level written part by part, and 256 permessage-deflate
frames of an exchange websocket inflated on one stream. The `engine-*` cases do
one piece of that work twice, through `System.ZLib` and through `mormot.lib.z`,
so one run compares the zlib a MoonCompiler program links for each (the same
one zlib; built with `-uMOONCOMPILER_SYSTEM_ZLIB`, `mormot.lib.z` takes mORMot's
own - its static zlib 1.2.11 on Win64, the system libz on Linux) and, on
Delphi, the RTL zlib behind both. The `zip-*` cases zip the market history
into an archive in memory and read it back through `System.Zip`, as MoonBot
stores a market's data. The data is generated
alike for every compiler; a digest depends on what went in and came out, never
on the compressed bytes. The first release has no `System.ZLib`: the program is left
out of a release comparison; `tools/zlib_delphi_gate.py` holds the product forms
to Delphi 12.2 in the Win64 full stage instead.

The `heartbeat` program is one composite application-shaped program with
several independently measured hot-path lines. It does not construct its own
server: it contains no network, files, logs, or infrastructure—only the
computational core of application work. On deterministic synthetic data, the
original data loop separately and end-to-end measures: generating exchange-info
JSON in two ways (direct String+Format code and mORMot DocVariant must produce
byte-for-byte identical documents—an embedded differential gate), parsing
DocVariant into market objects with a string symbol dictionary, byte-scanning a
trade-message stream with dictionary lookup into rings of 16-byte trades,
Sum(P*Q)/VWAP/min-max/rolling aggregates over the rings, radix-2 FFT and paired
correlation over price series, generic market sorting through an interface
comparer, and a text report through `Format`. This emulates the shape of an
application workload, not a MoonBot measurement: the code is standalone; only
the data distributions resemble production.

Additional lines model a large exchange order book (binary-search delta with
rare delete/reinsert and market-order sweep/VWAP), `Int64` sorting on
random/sorted/reverse/duplicate-heavy data, a binary request/cache/response
pass with a session dictionary and preallocated response, and a preallocated
timer min-heap. The complete JSON/market proof is calculated outside the
measured section, and the new state/output lines hash the whole final result;
these values are part of the cross-compiler oracle. A fast result must not come
at the cost of an unnoticed state or output distortion.

The `product-forms` program holds MoonBot's own hot routines with its data
layout (`product-forms/pulse_product_model.pas`, the bodies of `MarketsU.pas`,
`TradeTypes.pas` and `HelpClasses.pas` trimmed to what they compute): the
per-trade update of the recent price, the windows over the trade history, the
hour deltas over the packed 5-minute candles, the rebuild of the candles, a
market by name through the list and the dictionary, the batch over all markets.
The data are fields of the market objects and globals of that unit, not of the
program; Delphi 12.2 and MoonCompiler give one digest per case.

In particular, `product-forms/trade-buy-sell` reads a preloaded 30-second
window. Its unit is one history entry scanned. For the cost of an incoming
trade, use [trade-feed](trade-feed/README.md). The two programs use separate
executables so adding an ingress case leaves the window test's layout alone.

Each executable retains `quick`, `medium`, and `long` modes for targeted
diagnostics and reproduction of older results. Full release qualification uses
`pulse_full.py` or `pulse_both.py`, with calibrated equal work, twelve process
pairs and independent confirmation. Selecting the legacy `long` mode does not
invoke that release route and is not required before a release.

`repairs/pulse_repairs.dpr` is the compact causal performance gate for a repair
series. It is intentionally Moon-only and is run against pinned
`moon-baseline,moon-candidate` toolchains; the default Delphi/Moon run excludes
it. If a completed medium or long run fails only on process drift,
`pulse.py retry <result-directory>` repeats only the rejected mirrored case
matrices and never turns persistent drift into an aggregate result.

`rtl-boundaries` runs the same cases on Delphi Win64 and
MoonCompiler Win64/Linux. Each reader operation loads a binary component graph
and consumes either an object reference or a typed interface. Before dispatching
through the interface, the program checks its identity against the child's
queried interface. `handled-exception` raises and catches an ordinary exception.
`wordbool-array-roundtrip` encodes and decodes 64 Boolean flags.
The three Variant index cases each write 64 cells and then
read them all back (128 operations), arranged as 64, 8×8 or 4×4×4. A fourth
case checks all eight cells of a 2×2×2 cube, whose stride is correct across
the tested SDKs, so Linux has a comparable 3D workload. The resize
case grows and shrinks the last dimension of a 1-based matrix and checks fresh
and retained cells (two resizes). The copy-and-compare case makes an independent
copy of an eight-cell Variant array containing numbers and strings, compares
its values and releases it. MoonCompiler supports whole-array comparison.
Delphi 12.2 Win64 raises `EVariantInvalidOpError` in `VarSameValue` for this
pair of arrays. Compare this row between MoonCompiler SDKs only.
The two IStream cases copy exactly 64 or
32,781 bytes between prepared memory streams (one transfer). The preflight
checks status, both counts, positions, every copied byte and the following
guard byte. Two indexed-property setters consume an integer and a managed string
through preloaded RTTI descriptors and prepared arguments. Fixture construction runs outside the timed loop.

Use `pulse_rtl-boundaries list all` for discovery and
`pulse_rtl-boundaries quick <case>` for an individual oracle. A wrong result
exits before the first timing sample for that case. SDK 2.6.1 fails
`reader-interface` and `rtti-indexed-string` on both targets and
`vararray-3d` on Linux. Select the
remaining rows with `pulse.py run --mode medium --programs rtl-boundaries
--cases rtl-boundaries/<case>,...` for a before/after timing comparison.

The coverage contract is checked separately:

```powershell
uv run qualification/performance/tools/check_coverage.py
uv run qualification/performance/tools/check_coverage.py --release
uv run python -m unittest discover qualification/performance/tools
uv run qualification/performance/tools/check_case_loads.py <pulse executables>
```

The development check requires a complete plan and the presence of already
implemented sources. The release check additionally fails while at least one
mandatory family remains `planned`.

## Measurement controls

The method A/A batches and the long preflight's A/A and 64-to-66 work control
use one stack phase: `PULSE_STACK_PHASE=0`, so each case enters with
`rsp mod 4096 = 4088`. A random initial stack can put a spill at the same page
offset as a data load and change the cost of identical bytes. For example,
the StdDev control on Haswell was about 10% slower at one such phase; its
clean core, sibling and frequency checks still passed. The canonical phase
keeps that variable constant in the measurement controls, including retries.
Multithread controls keep their ordinary call path. Actual full Pulse pairs
continue to use the selected stack grid; this control is no guarantee that
every workload or stack phase is stable. The recorded phase, raw samples,
quality checks and accuracy thresholds remain part of the result.
Each raw process log and result record retains the full program and case name.
The per-attempt directory uses a stable program/case digest plus repeat and
attempt numbers, avoiding a duplicate long case name in nested release output
paths without merging distinct cases or retries.
On Windows, single-core cases target 100 ms of timed work per process (three
samples), giving the sibling idle counter a margin above its 50 ms
observability threshold. An observable timed window must keep the sibling at
least 99% idle; shorter or unavailable windows retain the conservative
whole-process idle check. Linux and multithread work targets are unchanged.

## Why a row goes red with the same code

A CPU can replay decoded instructions from its op cache. To look for conflicts,
[opcache_sets.py](tools/opcache_sets.py) estimates occupancy from a profile and
the linked image. Its Zen 3 model uses 64 sets of eight ways and groups 64-byte
lines by their offset within a 4 KiB page. Function entries, branch targets and
returns after calls can require multiple entries in one line. Actual packing and
indexing depend on the CPU. The tool's `zen4` preset currently reuses the Zen 3
parameters. Do not use its overflow threshold to diagnose Zen 4 hardware.

In a Zen 3 dictionary update experiment (256 keys, default hash), three
hot functions shared page offset `0x6c0`. The baseline took 46.4 cycles per
operation and the candidate 54.4. ICFetch rose from 0.31 to 100.5 per 1,000
cycles. Removing DS prefixes while keeping instruction positions fixed left
the cost at 53.7. Moving only `SetValue` to any of the other 63 line offsets
gave about 44.7. Moving just the hash or lookup function to another set also
helped. Moving the hash to another page at the same offset still cost 54.9.
The fast build with prefixes disabled had moved the RTL by 64 bytes.

- **Separate process variation from code placement.** The regular full
  run starts fresh processes from copies of one image per build and varies
  the stack phase. For a placement comparison, run
  [pulse_family.py](../release/pulse_family.py) with `--kind aa` for a
  control and `--kind bc` for two builds. It builds the original and three
  `PULSE_FILLER` variants per side and runs `stand_ab_gate.py`. Check the
  actual addresses of the hot loop and its callers in each image.
- **Check the proposed cause.** If the instructions match, compare branch
  misses, instruction delivery and data addresses. Move the suspected code
  while holding the other inputs fixed. A change in timing alone cannot
  identify an op-cache conflict.
- **Inspect the entire call path.** In a 67-byte `SetValue` with two virtual
  calls, a single line held the entry and two return addresses. Follow
  indirect targets as well. After flattening the dictionary update path
  to two functions, the measured family spread fell to 0.3%.

## A red row: first the op-cache sets, then the code

First verify the build profile, result, input and operation count. When
the instructions match but the timing changes, use the following controls.

1. Profile the case on both sides (elevated ETW timer sampling, one run each):

   ```powershell
   powershell -File qualification/performance/tools/profile_xperf.ps1 -Out base.txt -Command "<baseline exe> <case args>"
   powershell -File qualification/performance/tools/profile_xperf.ps1 -Out cand.txt -Command "<candidate exe> <case args>"
   ```

   Several runs share one hidden elevation: `-Jobs jobs.txt` with one
   `<dump><TAB><command>` line per run; each run keeps its own dump.

   On Linux: `perf record -e cpu-clock:u <exe> <args>; perf script -F ip > cand.txt`
   and `--profile-format perf` below (binutils `objdump`/`nm` on the path; the
   executable must carry symbols, `-gw3`, like every Pulse build the placement
   gate accepts).

2. Count the hot lines per set:

   ```powershell
   python qualification/performance/tools/opcache_sets.py <candidate exe> --profile cand.txt --min-samples 2 --suggest
   ```

   `OVERFLOW` marks a set over the model's threshold. Compare both profiles.
   `--suggest` searches for a single-function move that clears the estimated
   overflows. `--shift SYMBOL=+64` changes the calculation only. Without a
   profile, `--hot REGEX` includes cold lines, and `--pulse RESULT --case NAME`
   follows only direct callees of the measured body.

3. Check the same case at four placements with the same SDK, then with two SDKs.
   Use new output directories. These commands use paths relative to the repository.

   ```text
   python qualification/release/pulse_family.py --kind aa --candidate-toolchain sdk/B --output results/layout-aa --case hot-rtl/trystrtoint64-19
   python qualification/release/pulse_family.py --kind bc --baseline-toolchain sdk/A --candidate-toolchain sdk/B --output results/layout-bc --case hot-rtl/trystrtoint64-19
   ```

   For a specific suspected conflict, move one function, keeping its instructions,
   callers and data fixed apart from required displacements. Verify the linked
   addresses and check that the counter and timing changes follow the move.
   Record any losses in other operations too.

For `opcache_sets.py` exit code 1 signals a modeled overflow. `--json` writes the
occupancy for a side-by-side diff. `test_opcache_sets.py` holds the model's
own negative controls (no overflow without a hot collision, cold lines of a
hot function not counted).

## Updating generated source

From the repository directory:

```powershell
uv run qualification/performance/tools/generate_local_pressure.py
```

The generated include is kept in Git. After generation, review it as an
ordinary source diff. The generator is not run on every build.

## MoonCompiler, Win64 Release

```powershell
$Root = (Get-Location).Path
$Source = "$Root\qualification\performance\local-pressure"
$Output = "$Source\build-moon"
New-Item -ItemType Directory -Force $Output | Out-Null
& "$Root\toolchain\bin\x86_64-win64\fpc.exe" `
  -n -dRELEASE "@$Root\toolchain\bin\x86_64-win64\fpc.cfg" -B `
  "-Fu$Root\qualification\performance\common" `
  "-FE$Output" "-FU$Output" `
  "$Source\local_pressure.dpr"
& "$Output\local_pressure.exe" quick all
```

## Delphi 12.2, Win64 Release

Open a RAD Studio command environment or call `rsvars.bat`, then:

```powershell
MSBuild.exe qualification/performance/local-pressure/local_pressure.dproj `
  /t:Build /p:Config=Release /p:Platform=Win64
& qualification/performance/local-pressure/build-delphi/local_pressure.exe `
  quick all
```

Both processes pin the benchmark thread to the first available CPU themselves.
Logs are compared without manually retyping numbers:

```powershell
uv run qualification/performance/tools/compare_local_pressure.py `
  qualification/performance/results/local-pressure/delphi.log `
  qualification/performance/results/local-pressure/moon.log `
  --baseline-name Delphi --candidate-name Moon
```

The comparator calculates `ticks/call` from short batch samples. The primary
number is the half-sample mode of the dense cluster; upper interrupt/deschedule
outliers are filtered only when they exceed
`median + max(12 * MAD, median)`, that is, at least twice the median. The
report retains median, mean, min, max, and the exact count of discarded samples.
Raw logs are never replaced by a summary table.

Gross `ticks/call` includes loop and indirect-call overhead and is therefore
the honest primary number. The separate derived `case - empty` table shows the
body cost relative to an identical empty call site; it does not replace the
gross result. The cost of two TSC reads is measured once per batch, published
as `tsc_overhead`, and not silently subtracted.

`results` and build directories are intentionally excluded from Git. The final
qualification runner stores versioned evidence separately together with
compiler/config/MM, source, and executable hashes.

The standalone [quiet order-polling program](threads/MOONSHOT_IDLE.md) compares
CPU cost and selected-thread event response for a source-derived 92-worker
scenario. It is registered in the coverage manifest and run explicitly with
`tools/pulse_moonshot.py`; paced waits are not throughput-score cases.
