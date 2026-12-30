"""Compile and link on Windows. Execution is covered separately on Apple silicon."""
import argparse
from pathlib import Path
import re
import struct
import subprocess
from tempfile import TemporaryDirectory


def macho(path, kind):
    data = path.read_bytes()
    magic, cpu, _, filetype, count, size = struct.unpack_from('<6I', data)
    if (magic, cpu, filetype) != (0xfeedfacf, 0x100000c, kind):
        raise ValueError(f'Not the requested ARM64 Mach-O image: {path}')
    offset = 32
    commands = set()
    for _ in range(count):
        cmd, length = struct.unpack_from('<II', data, offset)
        commands.add(cmd)
        if cmd == 0x32 and struct.unpack_from('<II', data, offset+8)[:2] != (1, 11 << 16):
            raise ValueError(f'Unexpected macOS deployment target in {path}')
        offset += length
    if offset != 32 + size or not {0x32, 0x1d, 0xc} <= commands:
        raise ValueError(f'Missing platform, code signature or system imports: {path}')


def check(sdk):
    binary = sdk/'bin'
    with TemporaryDirectory() as tmp:
        work = Path(tmp)
        def run(*args):
            subprocess.run(args, cwd=work, check=True)
        fpc = [binary/'fpc.exe', '-Paarch64', '-Tdarwin', '-B', '-FU.', '-FE.']
        # Tweak neither the caller's PATH nor its normal fpc.cfg.
        (work/'Width.dpr').write_text("""program Width;
uses dl, BaseUnix, SysUtils, CustApp, SyncObjs, System.RegularExpressions;
{$if declared(dlinfo)}{$fatal dlinfo is unavailable on Darwin}{$endif}
{$if SizeOf(Char) <> 2}{$fatal Product Unicode profile required}{$endif}
{$ifndef FPC_REF_ACQUIRE}{$fatal ARM64 product profile required}{$endif}
{$R data.rc}
var Signals: TSigSet;
begin
  Writeln(TRegEx.IsMatch('Mac','a'));
  Writeln(FpSleep(0), FpSigPending(Signals), PtrUInt(@FpSigSuspend));
end.
""")
        (work/'data.rc').write_text('1 RCDATA "item.bin"\n')
        (work/'item.bin').write_bytes(b'MC_RESOURCE_CONTENT')
        run(binary/'fpc.exe', '-B', '-FU.', '-FE.', 'Width.dpr')
        if b'MC_RESOURCE_CONTENT' not in (work/'Width').read_bytes():
            raise ValueError('Missing resource data')
        macho(work/'Width', 2)
        (work/'Wide.dpr').write_text("""library Wide;
function SelectWidth(Value: UInt64; Wide: Boolean): UInt64; cdecl;
begin if not Wide then Value := Cardinal(Value); Result := Value; end;
function Large: UInt64; cdecl;
begin Result := UInt64(1) shl 50; end;
exports SelectWidth, Large;
begin end.
""")
        run(*fpc, '-dRELEASE', '-k-install_name', '-k@rpath/libWide.dylib', '-al', 'Wide.dpr')
        macho(work/'libWide.dylib', 6)
        asm = (work/'Wide.s').read_text(encoding='utf-8')
        if not re.search(r'\bmov\s+x0,\s*#1125899906842624\b', asm):
            raise ValueError('The host lost the high bits of the ARM64 constant')
        # Link every name, including bindings not referenced by the smoke programs.
        stubs = sorted((sdk/'stubs').rglob('*.tbd'))
        names = [name for stub in stubs for name in re.findall(r"'([_a-zA-Z0-9$]+)'", stub.read_text())]
        if len(stubs) != 5 or len(set(names)) != len(names) or len(names) < 372 or '_dlinfo' in names:
            raise ValueError('Unexpected Darwin stub inventory')
        (work/'imports.s').write_text('.data\n.p2align 3\n' + ''.join(f'.quad "{s}"\n' for s in names))
        run(binary/'clang.exe', '-target', 'arm64-apple-macos11', '-c', 'imports.s', '-o', 'imports.o')
        run(binary/'ld64.exe', '-arch', 'arm64', '-platform_version', 'macos', '11.0', '11.0',
            '-dylib', '-o', 'imports.dylib', 'imports.o', *stubs)
        macho(work/'imports.dylib', 6)
        print(f'WIN_DARWIN_LINK_PASS {len(names)} imports')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('sdk', type=Path)
    check(parser.parse_args().sdk.resolve())
