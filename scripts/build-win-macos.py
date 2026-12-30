"""Build a separate, relocatable Windows-hosted Darwin AArch64 toolchain."""
import argparse
import hashlib
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
LLVM = 'llvm-mingw-20261215-ucrt-x86_64'
LLVM_SHA = '3a8a99a53ba23f48e8f9c41214e3170a97aeb1b0b7d9dd2eb4e2c514669a2797'


def tools(archive, dest):
    with archive.open('rb') as f:
        if hashlib.file_digest(f, 'sha256').hexdigest() != LLVM_SHA:
            raise ValueError(f'Expected {LLVM}.zip')
    with zipfile.ZipFile(archive) as z:
        # Take the real clang driver, not the wrapper that forces a Windows target.
        # The Win32 host replaces .lld with .exe when resolving ld64.lld.
        names = {'clang-23.exe': 'clang.exe', 'ld.lld.exe': 'ld64.exe'}
        for name in [*names, 'libLLVM-23.dll', 'libclang-cpp.dll', 'libc++.dll',
                     'libunwind.dll', 'libwinpthread-1.dll']:
            with z.open(f'{LLVM}/bin/{name}') as src, (dest/'bin'/names.get(name, name)).open('wb') as out:
                shutil.copyfileobj(src, out)
        (dest/'licenses/LLVM-MINGW.txt').write_bytes(z.read(f'{LLVM}/LICENSE.TXT'))


def compiler(win, dest, work):
    src = work/'compiler'
    shutil.copytree(ROOT/'compiler', src, ignore=shutil.ignore_patterns('*.ppu', '*.o', '*.exe', 'units'))
    ide = win/'ide/bin/x86_64-win64'
    subprocess.run([ide/'msg2inc.exe', 'msg/errore.msg', 'msg', 'msg'], cwd=src, check=True)
    common = ['-n', f'-Fu{win}/ide/units/x86_64-win64/rtl', f'-Fu{win}/ide/units/x86_64-win64/*',
              f'-FD{ide}', '-dMOONCOMPILER_VANILLA_RUNTIME', '-Fusystems', '-B']
    # The released 2.7.0 host cannot bootstrap a correct optimized AArch64
    # constant emitter directly. Build the repaired host from this source first.
    host = work/'host'
    host.mkdir()
    subprocess.run([ide/'ppcx64.exe', *common, '-O1', '-dx86_64', '-Fux86_64', '-Fux86',
                    '-Fix86_64', '-Fix86', f'-FU{host}', f'-FE{host}', 'pp.pas'], cwd=src, check=True)
    subprocess.run([host/'pp.exe', *common, '-O3', '-daarch64', '-dMOONCOMPILER_DARWIN_CROSS', '-Fuaarch64', '-Fuarmgen',
                    '-Fiaarch64', '-Fiarmgen', '-dMOONCOMPILER_PRODUCT_RUNTIME', f'-FU{work}',
                    f'-FE{dest}/bin', '-ofpc.exe', 'pp.pas'], cwd=src, check=True)
    shutil.copy2(win/'bin/x86_64-win64/fpcres.exe', dest/'bin')


def refresh_dl(dest, work):
    # The 2.7.0 archive predates the Darwin dl correction. Recompile the unit
    # and all four direct PPU consumers together, never just swap dl.ppu.
    units = dest/'lib/fpc/3.3.1/units/aarch64-darwin'
    src = work/'dl'
    src.mkdir()
    args = [dest/'bin/fpc.exe', '-n', '-Tdarwin', '-O3', '-gw3', '-Ur', '-Sg',
            '-dMOONCOMPILER_VANILLA_RUNTIME', '-dUNICODERTL', '-dENABLE_DELPHI_RTTI',
            '-dMOONCOMPILER_DELPHI_CALLBACK_TYPES', f'-FD{dest}/bin',
            f'-Fu{units}/rtl', f'-Fu{units}/*', '-Fu.', '-FU.', '-FE.']
    args.extend(f'-Fi{ROOT}/{inc}' for inc in ('rtl/darwin', 'rtl/bsd', 'rtl/bsd/aarch64', 'rtl/unix',
                                              'rtl/inc', 'rtl/aarch64', 'packages/iconvenc/src'))
    for path in ('rtl/unix/dl.pp', 'rtl/inc/exeinfo.pp', 'rtl/inc/dynlibs.pas', 'rtl/unix/cthreads.pp',
                 'packages/iconvenc/src/iconvenc_dyn.pas'):
        unit = Path(path)
        shutil.copy2(ROOT/unit, src)
        subprocess.run([*args, unit.name], cwd=src, check=True)
        package = 'iconvenc' if unit.stem == 'iconvenc_dyn' else 'rtl'
        for ext in ('.ppu', '.o'):
            shutil.copy2(src/unit.with_suffix(ext).name, units/package)


def legacy_libc(llvm, dest, work):
    # 2.7.0 BaseUnix references three unprefixed C names. Replacing its PPU
    # invalidates 70 units. Supply private tail calls only to legacy clients
    # that actually reference them. Future SDKs use cdecl in oscdeclh.inc.
    binary = dest/'bin'
    ar = binary/'llvm-ar.exe'
    with zipfile.ZipFile(llvm) as z:
        ar.write_bytes(z.read(f'{LLVM}/bin/llvm-ar.exe'))
    source = work/'legacy.c'
    source.write_text("""extern unsigned sleep(unsigned);
extern int sigpending(void *);
extern int sigsuspend(const void *);
unsigned old_sleep(unsigned n) __asm__("sleep");
int old_pending(void *p) __asm__("sigpending");
int old_suspend(const void *p) __asm__("sigsuspend");
unsigned old_sleep(unsigned n) { return sleep(n); }
int old_pending(void *p) { return sigpending(p); }
int old_suspend(const void *p) { return sigsuspend(p); }
""")
    subprocess.run([binary/'clang.exe', '-target', 'arm64-apple-macos11', '-O2', '-fvisibility=hidden',
                    '-c', source, '-o', work/'legacy.o'], check=True)
    subprocess.run([ar, 'rcs', dest/'stubs/libmc270.a', work/'legacy.o'], check=True)
    ar.unlink()
    with (binary/'fpc.cfg').open('a') as cfg:
        cfg.write('-k-lmc270\n')


def configure(dest):
    base = (dest/'etc/moon-base.cfg').read_text().splitlines()
    profile = (dest/'etc/fpc.cfg').read_text().splitlines()
    if not base[0].startswith('-XR') or profile[0] != '#INCLUDE $FPCBINDIR/../etc/moon-base.cfg':
        raise ValueError('Unsupported macOS SDK configuration')
    # No host Xcode path or native dsymutil. Keep the product MM, aliases and profile.
    profile.remove('-Xg')
    flags = ['-Cg', '-XLL', '-FF', '-FD$FPCBINDIR', '-Fl$FPCBINDIR/../stubs',
             '-Ff$FPCBINDIR/../stubs', '-XLApthread=c', '-XLAm=c', '-XLAdl=c',
             '-k-platform_version', '-kmacos', '-k11.0', '-k11.0']
    (dest/'bin/fpc.cfg').write_text('\n'.join(flags + base[1:] + profile[1:]) + '\n', encoding='utf-8')
    for name in ('moon-base.cfg', 'fpc.cfg'):
        (dest/'etc'/name).unlink()
    (dest/'etc').rmdir()


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--win', type=Path, default=ROOT/'toolchain', help='Installed Win64 SDK including IDE')
    ap.add_argument('--mac', type=Path, required=True, help='Native MoonCompiler macOS ARM64 .tar.gz')
    ap.add_argument('--llvm', type=Path, required=True, help=LLVM + '.zip')
    ap.add_argument('--out', type=Path, required=True, help='New directory for the cross SDK')
    args = ap.parse_args()
    out = args.out.resolve()
    if out.exists():
        raise FileExistsError(out)
    out.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out.parent) as tmp:
        work = Path(tmp)
        dest = work/'test kit'
        (dest/'bin').mkdir(parents=True)
        subprocess.run(['tar.exe', '-xf', args.mac.resolve(), '-C', dest, './etc', './runtime',
                        './lib/fpc/3.3.1/units', './licenses', './profile.txt', './COMPILER-GPL.txt',
                        './COPYING.FPC', './COPYING.txt'], check=True)
        if 'platform=aarch64-darwin' not in (dest/'profile.txt').read_text().splitlines():
            raise ValueError('Expected the native ARM64 macOS archive')
        tools(args.llvm, dest)
        compiler(args.win.resolve(), dest, work)
        configure(dest)
        shutil.copytree(ROOT/'scripts/darwin-stubs', dest/'stubs')
        with args.mac.open('rb') as archive:
            if hashlib.file_digest(archive, 'sha256').hexdigest() == 'e7ecd0e9664e1138069f0cfddf38a0fb18db11f82fc34b5ce327a0865b6ea053':
                refresh_dl(dest, work)
                legacy_libc(args.llvm, dest, work)
        subprocess.run([sys.executable, ROOT/'qualification/macos-arm64/win_cross.py', dest], check=True)
        dest.rename(out)


if __name__ == '__main__':
    main()
