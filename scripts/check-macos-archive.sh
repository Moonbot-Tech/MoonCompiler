#!/bin/bash
# Exercise the extracted files, including a change of Xcode installation.
set -euo pipefail
src=$(cd "$(dirname "$0")/.." && pwd)
sdk=$(cd "${1:?unpacked SDK}" && pwd)
orm="$sdk/../mormot"
cmp "$sdk/runtime/mm/mormot.core.fpcx64mm.pas" "$orm/core/aarch64-darwin/mormot.core.fpcx64mm.pas"
test -f "$orm/static/aarch64-darwin/sqlite3.o"
test -x "$sdk/bin/configure-xcode"
"$sdk/bin/configure-xcode"
for cfg in "$sdk/etc/moon-base.cfg" "$sdk/ide/etc/fpc.cfg"; do
  test "$(head -1 "$cfg")" = "-XR$(xcrun --sdk macosx --show-sdk-path)"
done
test "$("$sdk/bin/fpc" -iTP)" = aarch64
test "$("$sdk/bin/fpc" -iTO)" = darwin
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
printf "%s\n" "program Width; begin Writeln(SizeOf(Char)); end." > Width.dpr
"$sdk/ide/bin/fpc" -B Width.dpr
test "$(./Width)" = 1
"$sdk/bin/fpc" -B Width.dpr
test "$(./Width)" = 2
for profile in debug release; do
  opts=(-dDEBUG)
  if [ "$profile" = release ]; then opts=(-dRELEASE); fi
  mkdir "$profile"
  for path in qualification/suite/tests/rtl-api/rtl_api_compiler_identity.dpr \
              qualification/macos-arm64/tests/{PublishOnce,QuoteNumbers}.dpr; do
    "$sdk/bin/fpc" -B -FU"$profile" -FE"$profile" "${opts[@]}" "$src/$path"
    "$profile/$(basename "$path" .dpr)"
  done
done
echo MACOS_ARCHIVE_PASS
