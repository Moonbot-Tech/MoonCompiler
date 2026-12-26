# Release qualification

The purpose is to find all actionable failures cheaply, repair them together,
then qualify the complete candidate once. No corpus, optimization level,
semantic oracle, archive test, or platform is removed to make the run faster.
A partial pass is never a release pass. Performance gains, regressions and
accepted trade-offs come from the Pulse report, not a vote over test counts.

## Prepare and inspect without starting qualification

Copy `hosts.example.json` to an ignored local configuration and set the two
checkout paths, Python executables, baseline toolchains/MM sources, run
folders, SSH command and resource budgets. Both checkouts must contain the
same committed candidate. Each host owns its own run folder and evidence.
The baseline is a frozen installed release, including its original MM; an
older archive can use an explicit `baseline_mm_source` from its source tree.
The RTL profile gate takes GNU make from `MOONBOT_MAKE`, next to
`MOONBOT_BOOTSTRAP_FPC`, from the bootstrap `scripts/Install-FpcBootstrap.ps1`
installs, or from `PATH`, in that order.
The optimizer PPU gate uses that bootstrap separately from the product compiler:
`MOONBOT_BOOTSTRAP_FPC` overrides its path; otherwise Windows uses the installer's
`%LOCALAPPDATA%\MoonCompiler\bootstrap\3.2.2\bin\i386-win32\fpc.exe`, and Linux
uses `/usr/bin/fpc`. CI passes its already installed 3.2.2 bootstrap explicitly.
The old compiler must build a real PPU which the product then rejects with a
PPU version diagnostic; a missing dependency cannot count as a negative pass.
This short `optimizer_ppu` prerequisite runs in Light on every invocation,
including resume and final Light. Its external compiler, configuration and RTL
are outside the installed product's content identity, so an earlier result is
never reused for it.

```powershell
python qualification/release/qualify_both.py plan --config .qualification/release-hosts.json
```

This command only prints the route and commands. It does not connect to a
host, build a compiler, create run state, or execute any qualification gate.
The per-host `qualify.py plan --run-dir PATH --platform win64 --mode full`
validates the local matrix and displays stages, worker slots, estimates and
timeout ceilings without executing jobs. Use `linux` for the other platform.

## The authorized release run

When the owner asks to start qualification:

```powershell
python qualification/release/qualify_both.py run --config .qualification/release-hosts.json
```

When only performance measurement is excluded, add `--skip-pulse`. This omits
only `pulse_report`; all functional corpora, delivery/archive/Lazarus checks,
the separate zlib/Delphi gate and final Light remain mandatory. No baseline
toolchain is needed for this route. Its ledger and final verdict explicitly
record `correctness-without-pulse`; changing this scope requires a new run
directory. The one-host runner accepts the same flag on every invocation.

The coordinator checks clean tracked sources and equal HEADs, then runs each
stage on Windows and Linux concurrently. Both must succeed before advancing:

1. **Light:** build and short broad/runner checks.
2. **Medium:** focused semantic, RTL, ABI, layout, configuration and API gates.
3. **Full functional:** complete Devil, upstream and mORMot/MM corpora.
4. **Delivery:** archive consumer/install smoke and Lazarus.
5. **Pulse:** the complete fixed-work comparison with short A/A controls and
   independent confirmation of the release shortlist, on an otherwise idle host.
6. **Final Light:** replay on the frozen final HEAD and the installed artifact
   that passed Full, plus the history audit. The build prerequisite verifies
   that artifact's complete content identity and original build evidence;
   it does not replace the artifact with another build.

The coordinator synchronizes the hosts at Light, Medium, Full and final Light.
Inside Full, each host enforces functional -> delivery -> Pulse barriers.
A failure does not cancel unrelated checks within its stage. It blocks later
stages; the report retains every failure and every completed attempt. Fix the
findings as a batch, update both checkouts, and repeat the same command/run
folders. The candidate is frozen again at the beginning of that invocation.
If HEAD changes, final Light can run again only after every Full result still
matches the current inputs and its saved log. It replays every Light job on the
new exact HEAD and verifies the previously qualified SDK without rebuilding it.
Changed product inputs first require the affected Full checks to pass again;
source changes during a running invocation still fail that invocation.

The coordinator does not update source checkouts. Install the intended committed
revision on both hosts before running it. Do not rebuild or edit a checkout
while its qualification is active.

For one-host diagnosis, `qualify.py run --run-dir PATH --mode light|medium|full`
uses the same stage barriers. Supply `--baseline-toolchain PATH` (and, when
needed, `--baseline-mm-source FILE`) for Full. `--mode light --final` is allowed
only after every Full job is green for current inputs. `status` reads its ledger.

On a host with noisy single-CPU cores, set `pulse_single_cpus` in that host's
ignored configuration (for example, `"12,14"`), or pass
`--pulse-single-cpus 12,14` to the one-host runner. Pulse validates complete
pairs of distinct available physical CPUs and keeps its runner off them. The
multithread set still uses the normal full host selection, so eight-worker
cases remain in the release corpus. The selection is part of the Pulse job's
command fingerprint and ledger; repeat it on resume. After an intact failed
Pulse attempt, a full retry may choose new cores before final Light. That retry
starts a complete new Pulse attempt; it does not import old pairs, and retains
prior logs and unaffected functional results. Bounded completion still uses its
original CPU plan. No path changes the 12 pairs, semantic checks, A/A, idle
guards or confirmation.

An interrupted coverage pass uses the job's checkpoint directory on the next
attempt with matching inputs. The controller gives Pulse a two-minute margin
before the hard timeout to stop launching measurements and restore the host.
Only a finished task (one pair or one Move process batch) is reusable.
If the initial twelve pairs were clean and only independent confirmation
failed admission, bounded completion can repeat confirmation without replacing
the original screen. See [Pulse resume](../../doc/PERFORMANCE_QUALIFICATION.md#continuing-an-interrupted-pass).

## Optimizer and object-format contracts

Medium (including Light) and the two platform CI jobs run these installed-toolchain checks:

| Jobs | Required evidence |
|---|---|
| `effect_model`, `effect_identity` | Safe/dangerous storage and instruction effects; real compiler-temp and lexical-with carriers; observe off/on code, runtime and generic PPU identity. |
| `licm`, `licm_ppu` | Integer hoists remain useful, unsafe neighbours remain inside the loop, and PPU consumers own the optimization decision. |
| `exact_licm` | Exactly representable integer-to-FP conversions leave the loop; rounding modes, FP flags, mutation, aliases and register pressure preserve their semantics and existing integer hoists. |
| `setcc_compare` | Runtime answers and Pascal code shape retain useful SETcc/CMP1 removal, valid multiplication and indirect-call flags boundaries. |
| `tail_forwarding` | Installed Debug/Release profiles preserve runtime, unwind, cleanup and explicit frame contracts; Release removes eligible forwarding calls and frames. |
| `value_relations` | Unchanged integer comparisons retain their relation across floating comparisons and internal joins; ordinary scans remove a redundant branch while preserving NaN and mutation semantics. |
| `machine_facts` | Exact implicit USE/DEF facts, deterministic diagnostics with unchanged code, and rejection of stale generation facts. |
| `seh_regvar`, `address_gvn`, `managed_load_cse`, `loop_base` | Runtime oracles plus generated-code controls with the pass enabled, disabled and at its default; both useful work removal and unsafe boundaries are checked. |
| `optimizer_ppu` | Cold artifact determinism, warm PPU reuse and rejection of a real legacy PPU. |
| `case_storage` | Unknown enum/subrange values reach the fallback across dispatch strategies; 64-bit boundary labels, Boolean folding, stream input and warm PPU consumers preserve semantics. |
| `zeroext` | Seeds 1 and 24 through expression, unary, folding, unit and generic carriers in four compiler modes; no findings or accepted deviations. |
| `win_bigobj`, `linux_large_elf` | Actual large object section indexes and successful link/run beyond the small-object format boundary. Each runs only on its target OS. |
| `win_stack` | Win64 default and explicit stack sizes with both linkers, plus internal-linker runtime checks. |

These tests use the installed compiler and RTL after the build dependency.
Medium and both platform CI jobs also run source-only `setcc_ir`, `value_forward_ir`
and `value_relations_ir`. They build the actual compiler peephole and its dependencies
into fresh units using the ordinary IDE config. They check flags lifetime and legal
LEA scales, register/address representation, and preserved relations through joins
and writes. Their input signatures include the compiler sources as well as their
fixtures and installed toolchain. They are not installed-archive checks.
Zeroext also uses installed package units, including `SyncObjs` and Linux
`pthreads`; a minimal RTL-only transport needs those packages built by the same
compiler. Its explicit `--toolchain` selects the installed compiler, config and
MM source together, overriding lab environment variables in release and CI.
The Win64 stack gate needs the external linker shipped by the build.
Object-format checks have separate 1000/1300-second outer ceilings; they are
ordinary functional gates, rather than timing thresholds. Every new job requires
its own success marker as well as a zero exit code. Full includes all Medium jobs.

Research and destructive checks have separate entry points:

- On an idle host with a complete toolchain, run
  `python qualification/optimizer-core/f2/run_f2_perf.py` and
  `python qualification/optimizer-core/f3/run_f3_scaling.py` for loop-cost and
  compiler-scaling experiments. Their timing limits do not gate ordinary CI.
- In a disposable **Windows** clone with source RTL already built, run
  `python qualification/effect-observe/run_effect_sabotage.py --fpc BOOTSTRAP_FPC --make GNU_MAKE`
  and `python qualification/optimizer-core/f2/run_f2_sabotage.py --fpc BOOTSTRAP_FPC --make GNU_MAKE`.
  They mutate sources, rebuild and restore with Git; never run them in a checkout
  containing work to preserve. Stale mutation anchors require investigation, not
  an EXPECT update. Their Windows compiler/source-RTL layout is a prerequisite.
- For the Linux RTTI transition lab, use
  `bash qualification/suite/scripts/run_rtti_ppu_version_gate.sh OLD_TOOLCHAIN NEW_TOOLCHAIN qualification/suite/results/rtti-ppu-lab`.
  Both toolchains need `bin/fpc` and `etc/moon-base.cfg`; the old RTTI-capable lab
  build is distinct from the ordinary 3.2.2 bootstrap. This checks the actual old
  RTTI PPU and the new type catalog; the ordinary catalog gate remains mandatory.
- `qualification/optimizer-core/placement/tls_gd_pad_semantic/run_gate.py`
  requires a compiler and RTL both built with `-dtls_threadvars`, passed with
  `--compiler` and `--rtl`. The product's relocate-based TLS does not exercise
  that ABI. Use this lab gate when changing the GD TLS path.

Generators, minimizers and corpus preparation feed the corresponding gates;
they are not additional product verdicts. The `run_memory_mega.sh` wrapper's
runtime contract is already exercised by Full's `mm_current` job.

## Parallel work and resume

`--jobs` is a shared worker budget, including nested pools. `--memory-mb`
limits the sum of the working-set estimates declared in `matrix.json`.
These are scheduling estimates, not OS memory limits or measured guarantees.
Defaults are four slots and 8192 MiB; the host example gives separate budgets
for a development workstation and a larger Linux host. Measure actual peaks
and durations during the first authorized run before increasing concurrency.

Functional jobs may overlap when their resources differ. Jobs sharing the
suite/dependency trees or mORMot network fixtures retain the `suite` resource
lock. Product rebuilds and Pulse run alone. RTL-test already uses private
scratch directories; Forms/tracker/MM outputs belong to the current job.

The reporting gate accepts `--jobs`: independent profiles and exception/lifetime
cases run in bounded pools, with private build directories, reports, attachments
and HTTP/TLS receivers. Every original cold rebuild and assertion remains;
cases within a stateful profile keep their order. Its timing samples start only
after all correctness workers finish. The matrix reserves four worker slots
for this gate. No shared PPU cache is introduced.

Full Devil reserves its worker slots from the outer controller. After the cheap
prerequisite gates, independent stages overlap instead of waiting for a whole
group to finish. OS-backed process slots enforce one shared budget across all
gate runners; a Python controller waiting for children does not consume a slot.
Topology, build modes, resident profiles/ladder runs and optimization switches
use bounded parallel queues. Seeds and optimization profiles share those slots
without waiting for a complete seed wave. The standalone main runner still
divides its own worker budget between seeds and profiles. Every seed has its own generated
sources; each profile executes in its own output directory, isolating the
`dvl_io_*.tmp` files. A cold build precedes its PPU-reuse build; the latter
actually omits `-B`. Cross-profile and Delphi comparisons still see all builds.
Determinism compares two cold builds before PPU reuse changes their artifacts.
The modes gate's `no-rebuild` variant consumes the completed baseline's PPU
directory. RTL-test also accepts `--jobs`; each source keeps its modes in order
and executes in a private directory, including file-I/O fixtures.

Concurrency changes neither the corpus nor its oracles: all seeds, profiles,
cold/warm builds, switches, resident lifetime checks and finalization checks
remain mandatory. Main evidence records build and runtime wall times including
any wait for a process slot. Use a fresh work directory without `--resume` when
measuring a full-run duration; resumed passes are not full-run speed evidence.

Successful Devil stages and seeds have persistent checkpoints. Stage log hashes
and input identities guard reuse; failed stages/seeds repeat. Main checkpoints
retain compiler/runtime output used by the oracle. Reports are written as seeds
finish, so an interrupted sweep keeps its completed evidence. Wall-budget
forecasting happens between standalone waves; a partial seed set cannot report success.

A discovery pass carries only while the test command, test sources, parameters
and dependency inputs match. Dependencies on the product build use the actual
installed toolchain and MM content identity. Only the `built_utc` line of the
installed `profile.txt` is excluded: rebuilding identical product bytes at a
later time does not change the product. All profile options and witness hashes
remain inputs; the complete receipt stays in the archive and evidence.
A compiler source/comment edit can
trigger a rebuild; if it produces the same toolchain bytes, unaffected expensive
tests keep their evidence. Changing test sources or product bytes invalidates
those passes. The build input list stays conservative; this is not a heuristic
that guesses whether a compiler change matters. Baseline byte changes require
a new ledger. State cannot move to another host or checkout. Old ledgers without
these identities are conservatively rechecked.

Each completed matrix job also records its log content identity. Missing or
changed logs prevent reuse and final completion; discovery repeats only the jobs
whose evidence was lost. Final Light verifies the Full logs before and after
replay, so a status entry alone cannot replace the original execution evidence.

The final replay rejects source drift or any installed product change from
Full discovery. Its build verification log retains the original build HEAD,
log and input signature; it records verification, not a new compilation.
Rebuilding after Full can change archive timestamps, package receipts and tool
metadata even when the compiler itself is identical, and would replace the
artifact being qualified. Rebuilds belong to discovery and the explicit
compiler self-build, cold-build, PPU and Devil determinism checks, which are
unchanged. No new artifact fields are excluded from the content identity.
Carried observations retain their original HEAD; the final record establishes
byte identity and fresh Light evidence at the final HEAD.
Repack/audit history once after repairs, then finish HEAD-bound delivery checks
and final Light. Do not restart the heavy corpora solely to change commit IDs.

## Performance and delivery evidence

`pulse_release.py` uses the new Pulse report instead of the old long four-placement
A/A+B/C acceptance chain. The detailed placement workflow remains available for
investigating a particular code/layout effect. Short A/A controls remain part of
every release comparison; a failed control or mismatched semantic digest blocks
completion. Useful slowdowns and open numerical risks remain in `REPORT.md` for
human release review. A successful measurement is not approval of its trade-offs.

If a full Pulse run has only rejected process attempts, bounded completion can
fill its missing repeat pairs without reshooting accepted pairs. Keep the entire
original output, including `result.raw.json.gz`, `result.json`, executables and
logs. First bind every referenced log to its bytes:

```text
python qualification/release/pulse_completion.py manifest --source ORIGINAL_OUT
```

The command verifies the raw SHA recorded by `result.json`, writes
`SOURCE_LOGS_SHA256.json` once, and prints both SHA-256 values. A pre-existing
manifest is verified and left unchanged. Append `--pulse-complete-from
ORIGINAL_OUT --pulse-complete-sha256 RAW_SHA --pulse-complete-logs-sha256
LOGS_SHA` to the ordinary `qualify.py run --mode full` command, or set `pulse_complete_from`,
`pulse_complete_sha256` and `pulse_complete_logs_sha256` for that host in the
`qualify_both.py` host config. For the last failed Pulse attempt of the current
run, keep the same run directory. Before final Light begins, the controller can
bind that completion source once, preserving the failed observation and its
unchanged log. The installed SDK and its reusable build evidence must still
match; completion refuses any discovery rebuild. Other unchanged checks retain
their original evidence. A bound source cannot be replaced by another partial
measurement. Changing CPU selection requires a new run directory. Do not edit
results or the ledger to mark a failure passing.

Completion freezes the missing repeat grid before measurement. It verifies the
original and current source method, toolchains, memory managers, executable
bytes, host and log hashes, then uses the same fixed work, stack phase, variant
order and CPU assignment for each rejected pair. A Move retry includes its
whole original ordered batch. Fresh A/A and any newly required confirmations
run normally. Accepted original pairs remain byte-for-byte in the result; old
invalid attempts and new attempts keep separate logs and provenance. The stock
release validator still requires correct semantics and 12 valid pairs for every
case and confirmation. Any remaining gap is a failed qualification.

If completion itself fails, its original evidence must still be retained. Remove
all three completion arguments to start a fresh full Pulse in the same ledger;
this is allowed only after a failed completion attempt bound from that ledger.
No measurements are reused. The original SDK and build evidence stay frozen,
and final Light is still required. If that fresh full run needs completion, only
its last failed attempt can become the new source. Its hashed command must prove
a full invocation; the controller retains and verifies every prior origin log.
An original run with a genuine A/A cost or semantic failure is not eligible for
completion. There is one narrowly checked recovery for historical runs which
continued after a failed preflight: exactly five of its six original A/A pairs
must already satisfy the unchanged cost and semantic checks, and the remaining
pair must have been rejected only by core/SMT admission with all counters valid.
Completion remeasures that pair with its original calibration image, fixed work,
CPU assignment, order and stack phase. It preserves the five accepted pairs and
the original failed control, and requires the complete six-pair A/A to pass.
A fresh A/A and the full independent confirmation are still required. Any other
preflight failure requires a new full run. New full runs save `preflight.json`
and stop before the corpus if preflight fails.

The completion budget is 32 admission attempts per missing pair or new
confirmation pair. It stops at the first clean pair, preserving every rejected
attempt; it never selects by measured speed. Persistent interference still
fails qualification. A/A uses the same admission budget and unchanged six-pair
cost and semantic criteria.
This avoids restarting the whole completion after a brief burst of background
work. The source bridge accepts
only the exact reviewed old/new Git blobs for preflight admission and fail-fast behavior;
the workload and idle guards are unchanged. The historical RoundTo baseline
digest difference is accepted only with a full mathematical proof of the
candidate result: `semantic_match` remains false and that row has no speed
comparison.

Repeating the same bounded-completion command resumes the first clean pairs
already saved by earlier attempts of that job. It verifies the identical frozen
source and work plan, measurement source, executable bytes, raw counters and
process logs. A journal snapshot and log hashes accompany the reused pairs;
an interrupted final journal append is ignored. Only missing pairs are measured.
Partially completed Move batches still execute their full original context,
without replacing earlier accepted observations. Every new attempt requires its
own A/A control. This does not select faster observations or turn dirty pairs
into accepted measurements.
Only the missing cases of a partially completed Move batch must acquire new
clean pairs: already accepted context cases still execute, but cannot force
another retry. Windows targets 100 ms rather than 60 ms per process: fixed-work
runs had taken 38 ms after a 60 ms calibration target, below the existing
50 ms observation window. This policy change requires a fresh full Windows
matrix; old accepted pairs are not mixed with the new work budget. Linux's
unchanged policy can reuse its evidence through the exact reviewed source bridge.

Archive smoke packages the installed toolchain, unpacks outside the repository,
places pinned MoonORMot beside it, builds/runs Debug and Release consumers, then
installs the archive through `build toolchain` in a separate checkout. This is
part of Full, including individual failure logs and binary witness hashes.

`FINAL_EXACT_HEAD_PASS` means the functional/delivery route and measurement
completed with the required provenance. It does not publish a release or turn
Pulse regressions into an accepted performance decision.

## Verification of the controller itself

```text
python -m unittest discover -s qualification/release -p "test_*.py"
python -m unittest qualification.suite.tests.test_devil_runner_contracts
```

These use temporary synthetic jobs, fake compiler calls and small runner
fixtures. They do not run the product qualification, Full Devil or Pulse.
The checks cover stage/host barriers, failure collection, nested budgets,
resume, changed source/product identities, PPU reuse and report validation.
They also run in public CI and the Light controller stage.

Measured on 5 October 2026, the complete Devil gate took 561.1 seconds on
Windows with eight worker slots and 731.9 seconds on Linux with sixteen. This
includes its required cold builds, seeds, profiles and resident checks. It is
not a whole-release duration: product builds, delivery checks, Pulse and final
Light add their own work. Plan from the current host's receipts and effective
Pulse calibration, and report stage progress rather than treating timeout
ceilings as estimated running times.
