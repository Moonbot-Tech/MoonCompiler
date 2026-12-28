# Native MoonCompiler on Apple silicon

Download the `macos-arm64.tar.gz` archive from [Releases](https://github.com/Moonbot-Tech/MoonCompiler/releases).
Follow the [installation steps](SETUP.md#ready-made-toolchain-archives). Run
`toolchain/bin/configure-xcode` after extraction and whenever your active
Xcode installation changes. This updates the SDK path in both configurations.
The bootstrap compiler and Python are only required for a build from source.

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

The answers are `aarch64` and `darwin`. The build checks its vendored C sources, builds native zlib, Brotli and PCRE2
objects, and records the selected SDK path. Run `bin/configure-xcode` after
changing Xcode.
No global compiler configuration is required.

For projects using MoonORMot, System.Zip, HTTP or Moon.Diagnostics, put a
matching MoonORMot checkout in `$HOME/moon/mormot`, beside `toolchain`.
The checkout must contain `MOONORMOT_DARWIN_ARM64` in `core/mormot.core.base.pas`
and `static/aarch64-darwin/sqlite3.o`. Use MoonORMot 21 or newer. Check the ARM64 memory manager against the bundled source too.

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

## Sharing data between threads

On Apple silicon, use the synchronization operations in the application at
the point where one thread hands data to another. For one-time publication,
start with two shared, naturally aligned Integer variables initialized to zero.
The writer publishes the flag after writing the price. The reader checks the
flag before reading the price. Import `System.SyncObjs`.

```pascal
// Writer
Price := 100;
TInterlocked.Exchange(Ready, 1);

// Reader
If TInterlocked.CompareExchange(Ready, 0, 0) = 1 then
  UsePrice(Price);
```

The [runnable example](../qualification/macos-arm64/tests/PublishOnce.dpr)
uses the existing interlocked operations with acquire/release ordering.
CompareExchange is a read-modify-write operation. For hot readers, an
acquire load and a release store can avoid that extra work. The
[Arm examples](https://learn.arm.com/learning-paths/servers-and-cloud-computing/memory_consistency/examples/)
show how these operations work.

The RTL also supplies `System.ReadBarrier`, `System.WriteBarrier` and
`System.ReadWriteBarrier`. A fence alone cannot make a record copy atomic,
protect the lifetime of an object, or keep the writer from overwriting
data the reader is still using. For a mutable price and quantity, either
hold the same lock while updating and copying the pair, or establish
exclusive ownership of each slot until the consumer releases it.
Keep synchronization on both sides of the handoff.

## Verify

Use the [native suite](../qualification/macos-arm64/README.md) and the
[Apple silicon Pulse runner](../qualification/performance/DARWIN_ARM64.md).
The suite checks both profiles and compares Pascal declarations with the
selected Xcode headers. Run it from a full checkout. Pulse records native
wall and CPU times in nanoseconds. Compare runs on the same machine under
comparable conditions.
