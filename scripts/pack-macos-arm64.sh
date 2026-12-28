#!/bin/bash
# Build from the checked-out sources, then compile as a consumer of the archive.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(sed -n "s/^[[:space:]]*mooncompiler_version[[:space:]]*=[[:space:]]*'\([^']*\)';/\1/p" compiler/version.pas)
[[ -n "$version" && $(uname -sm) == 'Darwin arm64' ]]
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
boot=${1:-}
if [[ -z "$boot" ]]; then
  # The makefiles require FPC 3.2.2. Homebrew tracks newer releases.
  (
    cd "$work"
    curl --fail --location --retry 4 --output fpc.tar \
      https://downloads.freepascal.org/fpc/dist/3.2.2/aarch64-darwin/fpc-3.2.2.aarch64-darwin.tar
    echo '70e93eef29e46a5f7ff24c9689f9e82f3449ae805bc890dcf7709d85bfd1eecf  fpc.tar' | shasum -a 256 -c -
    tar -xf fpc.tar fpc-3.2.2.aarch64-darwin/binary.aarch64-darwin.tar
    tar -xf fpc-3.2.2.aarch64-darwin/binary.aarch64-darwin.tar base.aarch64-darwin.tar.gz
    tar -xzf base.aarch64-darwin.tar.gz
    ln -s ../lib/fpc/3.2.2/ppca64 bin/ppca64
  )
  boot="$work/bin/ppca64"
fi
test "$("$boot" -n -iV)" = 3.2.2
bash scripts/build-macos-arm64.sh "$work/build/toolchain" "$boot"
mkdir -p dist
archive="dist/mooncompiler-toolchain-v$version-macos-arm64.tar.gz"
COPYFILE_DISABLE=1 tar -czf "$archive" -C "$work/build/toolchain" .
sdk="$work/consumer/toolchain"
mkdir -p "$sdk"
tar -xzf "$archive" -C "$sdk"
pin=$(python3 -c "import json; print(json.load(open('qualification/suite/runner_manifest.json'))['mormot']['sources']['current']['commit'])")
git init -q "$work/consumer/mormot"
git -C "$work/consumer/mormot" fetch -q --depth=1 https://github.com/Moonbot-Tech/MoonORMot.git "$pin"
git -C "$work/consumer/mormot" checkout -q --detach "$pin"
# The packaged SDK must work after changing Xcode or moving to another machine.
sed -i '' '1s|^-XR.*|-XR/absent-sdk|' "$sdk/etc/moon-base.cfg" "$sdk/ide/etc/fpc.cfg"
bash scripts/check-macos-archive.sh "$sdk"
