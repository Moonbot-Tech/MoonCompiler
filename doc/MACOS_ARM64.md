# Native MoonCompiler on Apple silicon

This source build runs on macOS ARM64. It has its own SDK layout and native
qualification. The published Win64 and Linux x86-64 archives keep their own
profiles. The initial Mac port was exercised on an M6 with Xcode and a native
Free Pascal 3.2.2 bootstrap.

## Build

Use a new directory on a volume with enough room for two RTL builds and
the intermediate objects. Use paths without spaces for the FPC makefiles.
Install the Xcode command line tools and Python 3.9 or newer. Select the
macOS SDK with `xcode-select`. From a clean MoonCompiler checkout, run

```sh
mkdir -p "$HOME/moon"
bash scripts/build-macos-arm64.sh "$HOME/moon/toolchain" /absolute/path/to/ppca64
export PATH="$HOME/moon/toolchain/bin:$PATH"
fpc -iTP
fpc -iTO
```

The answers are `aarch64` and `darwin`. The build uses the selected Xcode
SDK path in its configuration. Rebuild after changing that path. It checks
the vendored C sources and builds native zlib, Brotli and PCRE2 objects.
No global compiler configuration is required.

For projects using MoonORMot, System.Zip, HTTP or Moon.Diagnostics, put a
matching MoonORMot checkout in `$HOME/moon/mormot`, beside `toolchain`.
The checkout must contain `MOONORMOT_DARWIN_ARM64` in `core/mormot.core.base.pas`
and `static/aarch64-darwin/sqlite3.o`. Early version 20 checkouts lack the
native port. Check the ARM64 memory manager against the bundled source too.

```sh
cmp "$HOME/moon/mormot/core/aarch64-darwin/mormot.core.fpcx64mm.pas" \
    "$HOME/moon/toolchain/runtime/mm/mormot.core.fpcx64mm.pas"
mkdir -p debug release
fpc -B -FUdebug -FEdebug Project.dpr
fpc -B -dRELEASE -FUrelease -FErelease Project.dpr
```

## Runtime contracts

* `bin/fpc` uses the product Unicode RTL. `ide/bin/fpc` uses a separate
  ordinary FPC ABI for tools. Keep their unit caches separate. Rebuild all
  application PPUs after changing compiler or RTL.
* The product binds `mormot.core.fpcx64mm` to the native ARM64 source. The
  historical unit name lets applications keep their existing uses lists.
  The allocator implements MoonShard, cross-thread frees, Compact and the
  diagnostic mode. The target uses native acquire/release instructions and
  does not request Apple TSO privileges. Application code that publishes
  shared values through ordinary loads and stores still needs its own review.
* Timed thread waits include termination of thread-local storage. When the
  host unloads a shared library while a foreign thread still has Pascal state,
  dyld retains the image until thread cleanup. After unloading, clients must
  not call previously resolved library functions.
* Retain the matching dSYM to resolve names and lines in diagnostic reports.
  Hardware fault contexts use the ARM64 PC and registers. Manual reports
  sample the current process's threads through Mach.
* The target uses Apple's C ABI and Darwin-specific Posix declarations.
  Linux scheduling controls, x86 assembly and Windows-specific services are
  outside this target. This SDK does not port an application or its UI.

## Verify

Use the [native suite](../qualification/macos-arm64/README.md) and the
[Apple silicon Pulse runner](../qualification/performance/DARWIN_ARM64.md).
The suite checks both profiles and compares Pascal declarations with the
selected Xcode headers. Run it from a full checkout. Pulse records native
wall and CPU times in nanoseconds. Compare runs on the same machine under
comparable conditions.
