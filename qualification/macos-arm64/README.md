# Native macOS ARM64 qualification

Run from a complete MoonCompiler source checkout on an Apple silicon Mac. Select the Xcode installation used for the SDK with `xcode-select`. The suite uses Python 3.9 or later, Bash, Clang, `otool`, `timeout`, `realpath`, `sha256sum`, and the standard command-line utilities with NUL-separated file lists. Use the installed product SDK built from the same source revision. Place the matching MoonORMot checkout with MOONORMOT_DARWIN_ARM64, its static SQLite object and its matching ARM64 MM in the mormot directory beside the SDK. From a clean checkout the native build and the qualification can be run as follows.

```sh
bash scripts/build-macos-arm64.sh "$HOME/moon-sdk" /absolute/path/to/bootstrap/ppca64
python3 -Bu qualification/macos-arm64/run.py --sdk "$HOME/moon-sdk" --jobs 3 --run-id native01
```

Use a new SDK destination and a fresh run identifier. Omit `--run-id` for a timestamp. Run identifiers use ASCII letters, digits, underscores and hyphens. The controller continues after a failed group and exits with a nonzero status if any selected group failed. Each group has a log under `qualification/suite/results/runs/native01`. The controller updates `report.json` there with the planned groups, compiler and configuration hashes, exact commands, durations and exit codes. The historical fixtures and Mega runner also write `native01-fixtures` and `native01-mega` next to that directory.

Select groups by appending their names to the command. Without names all 32 groups below run.

| Groups | Coverage |
| --- | --- |
| `tools`, `optimizer` | Installed ppudump (JSON, XML, 128-bit values and resource strings), fpcres with hard-linked and aliased paths, the MM pin, heap tracing and 56 optimizer checks |
| `chimera`, `resident` | Production-like compositions, long-running concurrent tests and cross-profile digests |
| `ownership`, `native`, `memory`, `compat` | System acquire loads, target-specific probes and diagnostics, full memory manager including failure paths, VCL compatibility |
| `fixtures`, `mega`, `repairs`, `tracker` | Reviewed regression inventories, semantic and diagnostic checks, and issue tracker cases |
| `posix` | Installed Posix units compared with the Xcode headers and libSystem exports, plus runtime checks at O-, O2 and O3 |
| `surface` | Both profiles, JSON and XML dumps of every installed RTL unit, compiler load traces and executable groups, code pages, collations and native Unix checks |
| `api`, `rtl` | RTL API contracts including dynamic library TLS lifetime, and the RTL semantic suite with the current source surface |
| `service`, `forms` | Service regressions with PPU replay and process exit checks, Omni and Integrated with six seeds at O2/O3, Mega computations and [effect checks](../suite/tests/mega/effects/README.md) |
| `namespace`, `monitor`, `exceptions`, `rtti`, `extra` | Namespace lookup with PPU reuse, monitor finalization, exception capture, RTTI enumeration and adjacent corpus checks |
| `devil`, `modes`, `env`, `stress`, `reject`, `finalization`, `zeroext` | All Devil layers and supporting gates. The primary run uses 200 cases per layer, seeds 1–3 and both fresh and reused PPUs |
| `topology`, `plant` | Unit relationships and initialization order |

## Reading the results

- `surface` separates incompatible managers and readers. It runs programs importing every RTL unit and reports the procedure entries in their interfaces. Those counts include overloads and type members. They measure the inventory, not executed branches. The terminal checks operate on a private PTY. The IPC check creates and removes its own semaphore.
- `posix` checks the C names referenced by both installed RTL profiles and executes two test programs. Their object files must directly import every declared Posix C binding at each optimization level. A name resolved by the loader alone says nothing about its signature or the application's use of it.

- `fixtures` compares reviewed outputs and diagnostics. The Zen-specific Bsf cases run with native O3. The Intel MOVSS operand probe is listed as x86-only. FPC 41679 must pass as required by its semantic oracle and the reviewed Win64 result. FPC 41541, 41594, 41598 and 41614 retain their documented compile-time deviations at both optimization levels. The runner records them as semantic defects even when they match exactly. Only the interrupted address prefix of an exception diagnostic and the target-specific generated specialization checksum in 41614 are normalized.
- `forms` uses the reviewed Win64 summaries because Extended has Double precision on both systems. Each run must reproduce the eight named deviations and its complete summary. The ARM64 atomic cascades must each issue twenty calls to the correct helper.
- `rtl` lists the five Intel-only assembler and CPU probes separately. Source target directives still apply. Calls in O3 listings are checked against ARM64 BL. The Unicode equality fast path is x86-specific, so ARM64 must call the general equality helper. The SDK profile must match `scripts/rtl-profile.txt`. The separate Linux/Windows RTL object comparison and Win64 assembly checks are target-specific.
- `namespace` omits the macOS univint package for the fixture that tests fallback to ScopeX.Collections. The system Collections unit would otherwise satisfy the unqualified name before namespace lookup.
- Linux-specific LD_PRELOAD fault injection, per-thread nice semantics, the Linux time-zone mount test, system FreeType headers and real Linux font rendering are outside this run. The FreeType loader still runs against three native C fixture libraries. The ELF/COFF unwind disassembler is x86-only. The optimizer group uses 28 programs at O- and O3. Intel register and ABI exercises and compiler probes for x86-only IR passes remain on the x86 hosts.
- The SDK and source checkout stay in place. The scripts write disposable build products and logs to the suite results directories. Preserve the JSON and logs when retaining evidence from a run.

The tools group compiles an RC file, verifies the original input bytes after
compilation, and reads the embedded value at run time. The native group
uses the installed Debug and Release profiles to generate reports and
checks actual source lines and the original context across thread transfers.
It also exercises 6,000 short-lived thread joins across three optimization levels.

The `forms` group runs the same value-copy, indexing and JSON checks as the
x86 builds. The independent `compat` group includes the JSON writers and
requires at least 764 passing cases. The native group also checks quoted and raw numbers, integer precision above 2^53 and invalid JSON numbers with MoonORMot. Use the matching source snapshot for
both groups. An older test runner can omit an entire test unit.

## MoonORMot and Pulse

The two full library corpora are separate from the application SDK tests.
Use the matching product tree for the current corpus and the archived source
for the historical corpus. Keep each corpus with its own static units and
test data. Run the suites sequentially because they share loopback ports.
For the runtime gate, provide the matching OpenSSL executable, configuration
and shared libraries. Set `OPENSSL_LIBPATH` to the directory containing the
libraries with a trailing slash when they are outside the loader search path.

```sh
sdk="$HOME/moon-sdk"
python3 -Bu qualification/suite/scripts/run_runtime_mormot_gate.py \
  --compiler "$sdk/bin/fpc" --rtl "$sdk"/lib/fpc/*/units/aarch64-darwin/rtl \
  --mormot "$sdk/../mormot" --product-mm --modes O- O2 O3 \
  --option="-XR$(xcrun --sdk macosx --show-sdk-path)" --results "$HOME/moon-orm-run"
python3 -Bu qualification/performance/tools/pulse_darwin.py "$sdk" "$sdk/../mormot" "$HOME/moon-pulse"
```

A historical library corpus needs its own ARM64 SQLite object and the
[Darwin ABI adjustments](corpus-darwin.patch) against the source tree at
`bc189414f1b9ea163d24029cc8e814405e8e0cb5`. Apply this patch inside the
corpus workspace containing the `src` directory. The product source already
contains these adjustments. The historical run uses the 2.4 stable archive
and its own `static/dev.sha256`, independently of the 2.3 product object.

Use a fresh output directory for each invocation. The [build notes](../../doc/MACOS_ARM64.md)
describe the expected profile, lookup paths and native dependencies.
