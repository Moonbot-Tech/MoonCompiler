#!/bin/bash
# Point both shipped profiles at the local SDK after extraction or an Xcode change.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
sdk=$(xcrun --sdk macosx --show-sdk-path)
[[ -d "$sdk" && "$sdk" = /* ]] || { echo 'No active macOS SDK' >&2; exit 1; }
for cfg in "$root/etc/moon-base.cfg" "$root/ide/etc/fpc.cfg"; do
  read -r sysroot < "$cfg"
  [[ "$sysroot" == -XR* ]] || { echo "Missing SDK setting in $cfg" >&2; exit 1; }
  [[ "$sysroot" == "-XR$sdk" ]] && continue
  { printf '%s\n' "-XR$sdk"; tail -n +2 "$cfg"; } > "$cfg.new"
  mv "$cfg.new" "$cfg"
done
printf 'MoonCompiler macOS SDK: %s\n' "$sdk"
