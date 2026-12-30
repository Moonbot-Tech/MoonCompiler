#!/bin/bash
# Run on Apple silicon with Xcode and a native FPC bootstrap compiler.
# Usage: bash scripts/build-macos-arm64.sh /absolute/path/to/new-sdk [ppca64]
set -euo pipefail
[[ $(uname -sm) == "Darwin arm64" ]] || { echo 'Requires macOS arm64' >&2; exit 1; }
src=$(cd "$(dirname "$0")/.." && pwd)
out=${1:?Specify the new SDK directory}
[[ $out = /* && ! -e $out && ! -L $out ]] || { echo 'Use an unused absolute SDK path' >&2; exit 1; }
boot=$(command -v "${2:-ppca64}")
boot="$(cd "$(dirname "$boot")" && pwd)/$(basename "$boot")"
[[ $("$boot" -n -iTP) = aarch64 && $("$boot" -n -iTO) = darwin ]]
export PATH="$(dirname "$boot"):$PATH"
sdk=$(xcrun --sdk macosx --show-sdk-path)
mkdir -p "$(dirname "$out")"
work=$(mktemp -d "$(dirname "$out")/.moon-build.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
[[ "$work$sdk$boot" != *' '* ]] || { echo 'FPC makefiles require paths without spaces' >&2; exit 1; }
root="$work/src"
dest="$work/sdk"
mkdir "$root"
cd "$src"
paths=(doc/LICENSING.md Makefile Makefile.fpc fpmake.pp fpmake_add1.inc fpmake_proc1.inc compiler packages rtl runtime scripts/build-darwin-native.py scripts/configure-xcode.sh scripts/rtl-profile.txt utils)
# Keep generated PPUs and fpmake executables out of the source checkout.
if [[ -e .git ]]; then
  git ls-files -z -- "${paths[@]}" | tar -cf - --null -T - | tar -xf - -C "$root"
else
  tar -cf - "${paths[@]}" | tar -xf - -C "$root"
fi
cd "$root"
profile=$(grep '^-O' scripts/rtl-profile.txt | tr -d '\r')
c="$root/compiler/ppca64"
plain="-n -O2 -dMOONCOMPILER_PRODUCT_RUNTIME -dMOONCOMPILER_VANILLA_RUNTIME -XR$sdk"
python3 scripts/build-darwin-native.py
make -j1 all FPC="$boot" OPT="$plain"
version=$("$c" -n -iV)

mkdir -p "$dest/bin" "$dest/etc"
cp "$c" "$dest/bin/ppca64"
ln -s ppca64 "$dest/bin/fpc"
cp utils/fpcres/bin/aarch64-darwin/fpcres utils/fpcm/bin/aarch64-darwin/fpcmake \
  utils/fpcmkcfg/bin/aarch64-darwin/fpcmkcfg compiler/utils/ppudump "$dest/bin/"
install -m 755 scripts/configure-xcode.sh "$dest/bin/configure-xcode"
mkdir -p "$dest/runtime/mm"
cp runtime/mm/aarch64-darwin/mormot.core.fpcx64mm.pas "$dest/runtime/mm/"
for kind in ide lib;do
  if [ "$kind" = lib ];then
    opt="-n -XR$sdk $profile -dMOONCOMPILER_VANILLA_RUNTIME -dUNICODERTL -dENABLE_DELPHI_RTTI -dMOONCOMPILER_DELPHI_CALLBACK_TYPES"
    make -C rtl clean FPC="$c"
    make -C rtl -j1 all FPC="$c" OPT="$opt"
    make -C packages clean FPC="$c" FPMAKEOPT="--NoIDE=1 -T 3"
    make -C packages -j1 all FPC="$c" OPT="$opt" FPMAKEOPT="--NoIDE=1 -T 3"
  fi
  units="$dest/$kind/fpc/$version/units/aarch64-darwin"
  mkdir -p "$units"
  cp -R rtl/units/aarch64-darwin "$units/rtl"
  for dir in packages/*/units/aarch64-darwin;do
    if [ -d "$dir" ] && ls "$dir"/*.ppu >/dev/null 2>&1;then
      pkg=$(basename "$(dirname "$(dirname "$dir")")")
      cp -R "$dir" "$units/$pkg"
    fi
  done
  cp rtl/inc/zlib/aarch64-darwin/moonzlib_*.o "$units/rtl/"
  cp packages/vcl-compat/native/brotli/aarch64-darwin/*.o "$units/vcl-compat/"
  cp packages/libpcre/native/aarch64-darwin/*.a "$units/libpcre/"
  find "$units" -name '*.ppu'|wc -l
done
cp -R "$root/runtime/mormot" "$root/runtime/moonormot.need.inc" "$dest/runtime/"
mkdir -p "$dest/runtime/reporting/native"
cp runtime/reporting/{*.pas,moon_diagnostics_darwin.inc,LICENSE.md} "$dest/runtime/reporting/"
cp runtime/reporting/native/moon_diagnostics_darwin.c "$dest/runtime/reporting/native/"
clang -O2 -Wall -Werror -arch arm64 -mmacosx-version-min=11.0 -c "$root/runtime/reporting/native/moon_diagnostics_darwin.c" -o "$dest/runtime/reporting/native/moon_diagnostics_darwin.o"
echo "-XR$(xcrun --sdk macosx --show-sdk-path)" > "$dest/etc/moon-base.cfg"
cat >> "$dest/etc/moon-base.cfg" <<'MC'
-Fu$FPCBINDIR/../lib/fpc/@VERSION@/units/$FPCTARGET
-Fu$FPCBINDIR/../lib/fpc/@VERSION@/units/$FPCTARGET/*
-Fu$FPCBINDIR/../lib/fpc/@VERSION@/units/$FPCTARGET/rtl
-Sgic
-viwn
-dPOSIX
-dMOONCOMPILER_UNICODE_DEFAULT
-dMOONBOT_MM_PROFILE_REQUIRED
-dFPCMM_BOOSTER
-dFPCMM_MOONSHARD
-dNOPATCHRTL
--pinned-unit=mormot.core.fpcx64mm=$FPCBINDIR/../runtime/mm/mormot.core.fpcx64mm.pas
MC
cat > "$dest/etc/fpc.cfg" <<'MC'
#INCLUDE $FPCBINDIR/../etc/moon-base.cfg
-Mdelphi
-Municodestrings
-MduplicateLocals
-Madvancedrecords
-Marrayoperators
-Munderscoreisseparator
-Mfunctionreferences
-Manonymousfunctions
-Minlinevars
-Mimplicitgenerics
-Mautoderef
-FNSystem
-UaSystem.SysUtils=SysUtils
-UaSystem.Variants=Variants
-UaSystem.Classes=Classes
-UaSystem.DateUtils=DateUtils
-UaSystem.Math=Math
-UaSystem.Types=Types
-UaSystem.TypInfo=TypInfo
-UaSystem.Rtti=Rtti
-UaSystem.StrUtils=StrUtils
-UaSystem.Character=Character
-UaSystem.SyncObjs=SyncObjs
-UaSystem.Generics.Defaults=Generics.Defaults
-UaSystem.Generics.Collections=Generics.Collections
-UaSystem.IniFiles=IniFiles
-UaSystem.SysConst=SysConst
-UaSystem.RTLConsts=RTLConsts
-UaZLib=System.ZLib
-UaZip=System.Zip
-Fu$FPCBINDIR/../runtime/mm
-Fu$FPCBINDIR/../runtime/reporting
-Fo$FPCBINDIR/../runtime/reporting/native
-Fu$FPCBINDIR/../runtime/mormot
-Fu$FPCBINDIR/../../mormot/*
-Fl$FPCBINDIR/../../mormot/static/$FPCTARGET
-gl
-gw3
-Xg
-Ci
-Co-
-Cr-
-Ct-
#IFDEF RELEASE
-uDEBUG
-O3
-Sa-
#ELSE
-dDEBUG
-O-
-Sa
#ENDIF
MC
sed -i '' "s/@VERSION@/$version/g" "$dest/etc/moon-base.cfg"
mkdir -p "$dest/ide/bin" "$dest/ide/etc"
cp "$dest/bin/"{ppca64,fpcres} "$dest/ide/bin/"
ln -s ppca64 "$dest/ide/bin/fpc"
printf '%s\n' "-XR$sdk" "-Fu\$FPCBINDIR/../fpc/$version/units/\$FPCTARGET/*" \
  "-Fu\$FPCBINDIR/../fpc/$version/units/\$FPCTARGET/rtl" -dMOONCOMPILER_VANILLA_RUNTIME > "$dest/ide/etc/fpc.cfg"
cp runtime/mm/LICENSE.md "$dest/runtime/mm/"
cp rtl/COPYING.FPC rtl/COPYING.txt "$dest/"
mkdir -p "$dest/licenses"
cp doc/LICENSING.md rtl/inc/zlib/LICENSE-zlib.txt packages/vcl-compat/native/brotli/LICENSE-brotli.txt \
  packages/libpcre/native/{LICENSE-PCRE2,LICENSE-SLJIT}.txt "$dest/licenses/"
cp compiler/COPYING.txt "$dest/COMPILER-GPL.txt"
printf '%s\n' 'platform=aarch64-darwin' "rtl_options=$profile" "compiler=$version" > "$dest/profile.txt"
mv "$dest" "$out"
printf 'Native SDK: %s\n' "$out"
