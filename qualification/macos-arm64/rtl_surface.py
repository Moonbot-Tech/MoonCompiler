"""Exercise every installed RTL unit without putting mutually exclusive managers together."""

from pathlib import Path
import json
import os
import pty
import termios
import re
import subprocess as sp
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from xml.parsers import expat

ROOT = Path(__file__).resolve().parents[2]


def run(cmd, out, timeout=30, stdin=sp.DEVNULL):
    p = sp.run(
        cmd,
        stdin=stdin,
        cwd=out,
        timeout=timeout,
        capture_output=True,
        env=dict(os.environ, TMPDIR=str(out), TERM='xterm'),
    )
    if p.returncode:
        raise SystemExit(f'{cmd[0]}: {p.returncode}\n' + (p.stdout + p.stderr).decode(errors='replace')[-900:])
    return p.stdout


def probe(sdk, mode, name, names, out, flags=(), body='', declarations=''):
    folder = out / name
    folder.mkdir()
    src = folder / 'probe.dpr'
    if mode and name not in ('cmem', 'fpwidestring'):
        names = ['cthreads', 'cwstring'] + names
    units = 'uses ' + ','.join(names) + ';' if names else ''
    src.write_text(
        f"program probe;\n{{$mode objfpc}}\n{units}\n{declarations}\nbegin\n{body}\nWriteLn('TEST_OK');\nend.\n"
    )
    fpc = sdk / mode / 'bin/fpc'
    log = run([fpc, '-vu', '-FU.', '-FE.', '-dRELEASE', '-O3', *flags, src], folder)
    trace = log.decode(errors='replace')
    selected = set(re.findall(r'finished loading unit ([\w.]+)', trace.lower()))
    files = [Path(s) for s in re.findall(r'PPU Name: (.*\.ppu)$', trace, re.M)]
    if 'TEST_OK' not in run([folder / 'probe'], folder, 10).decode(errors='replace'):
        raise SystemExit('missing result for ' + name)
    return {p.resolve() for p in files if p.stem.lower() in selected}


def inspect(sdk, units, out):
    def read(fmt):
        return run([sdk / 'bin/ppudump', fmt, '-VISD', *units], out)

    expected = [p.stem.lower() for p in units]

    def entries(items):
        # Include type members and overloads. Do not count callback types as routines.
        for item in items:
            if item.get('Type') == 'proc':
                yield item
            yield from entries(item.get('Fields', []))

    counts = {
        item['Name'].lower(): sum(1 for _ in entries(item.get('Interface', []))) for item in json.loads(read('-Fj'))
    }
    if list(counts) != expected:
        raise SystemExit(f'wrong JSON unit names: {expected}')
    # ppudump emits sibling unit elements. Stream the large generic definitions.
    xml = read('-Fx')
    names = []
    stack = []
    parser = expat.ParserCreate()
    parser.StartElementHandler = lambda name, attrs: stack.append(name)
    parser.EndElementHandler = lambda name: stack.pop()
    parser.buffer_text = True

    def text(value):
        if stack == ['units', 'unit', 'name']:
            names.append(value.lower())

    parser.CharacterDataHandler = text
    parser.Parse(b'<units>')
    parser.Parse(memoryview(xml)[xml.index(b'\n') + 1 :])
    parser.Parse(b'</units>', True)
    if names != expected:
        raise SystemExit(f'wrong XML unit names: {expected}')
    return counts


def tables(units):
    seen = []
    for name in sorted(units):
        if re.fullmatch('cp(?:[0-9_]+|koi8_[ru])', name):
            p = next(
                (
                    ROOT / d / (name + '.pas')
                    for d in ['rtl/charmaps', 'packages/rtl-unicode/src/inc']
                    if (ROOT / d / (name + '.pas')).is_file()
                )
            )
            text = p.read_text(encoding='latin1')
            label = re.search("cpname\\s*:\\s*'([^']+)'", text, re.I)[1]
            number = re.search(r'\bcp\s*:\s*(\d+)', text, re.I)[1]
            entries = re.findall(r'unicode\s*:\s*(\d+)\s*;\s*flag\s*:\s*umf_(\w+)', text, re.I)
            byte, code = next(
                (b, u)
                for b, (u, flag) in enumerate(entries)
                if b >= min(128, len(entries) - 1) and flag == 'noinfo' and int(u)
            )
            seen.append(f"CheckMap('{label}',{number},{byte},{code});")
        if name.startswith('collation_'):
            p = ROOT / 'packages/rtl-unicode/src/collations' / (name + '.pas')
            label = re.search("COLLATION_NAME\\s*=\\s*'([^']+)'", p.read_text(), re.I)[1]
            seen.append(f"if FindCollation('{label}')=nil then Halt(9);")
    return '\n'.join(seen)


def unix_paths(fpc, out):
    source = Path(__file__).with_name('DarwinUnix.dpr')
    for opt in ('-O-', '-O2', '-O3'):
        run([fpc, '-FU.', '-FE.', opt, source], out)
        master, slave = pty.openpty()
        try:
            echo = termios.tcgetattr(slave)[3] & termios.ECHO
            log = run([out / source.stem], out, 10, slave)
            if b'TTY_OK' not in log or (termios.tcgetattr(slave)[3] & termios.ECHO) == echo:
                raise SystemExit(f'{opt} PTY change missing')
        finally:
            os.close(slave)
            os.close(master)


def check(mode, sdk, target, out):
    (root,) = (sdk / target).glob('*/units/aarch64-darwin')
    files = sorted(root.glob('rtl*/*.ppu'))
    units = {u.stem.lower(): u for u in files}
    if len(units) != len(files):
        raise SystemExit('duplicate RTL unit name')
    with ThreadPoolExecutor(4) as pool:
        counts = {}
        for batch in pool.map(lambda i: inspect(sdk, files[i : i + 8], out), range(0, len(files), 8)):
            counts.update(batch)
    unix_paths(sdk / mode / 'bin/fpc', out)
    covered = probe(sdk, mode, 'start', [], out)
    for name, flags in [
        ('heaptrc', ['-gh']),
        ('cmem', ['-dMOONCOMPILER_VANILLA_RUNTIME']),
        ('fpwidestring', []),
        ('lnfogdb', []),
        ('fpextres', []),
        ('clocale', []),
        ('lineinfo', ['-gl-']),
    ]:
        covered.update(probe(sdk, mode, name, [] if name == 'heaptrc' else [name], out, flags))
    for group in sorted(set(p.parent.name for p in units.values())):
        names = sorted(n for n, p in units.items() if p.parent.name == group and p not in covered)
        if group == 'rtl-unicode':
            names.extend(x for x in ['charset', 'unicodedata'] if x not in names)
            declarations = """procedure CheckMap(const N:AnsiString; Id,B,U:Word);
var M:PUnicodeMap;
    Bytes:array[0..1] of AnsiChar;
    W:array[0..1] of Word;
begin
  M:=GetMap(Id);
  if (M=nil) or (GetMap(N)<>M) then begin WriteLn('map ',N,' number ',Id); Halt(2);end;
  if (GetUnicode('A',M)<>65) or (GetAscii(65,M)<>'A') then Halt(3);
  if B<256 then begin
    if GetUnicode(AnsiChar(B),M)<>U then Halt(4);
  end else begin
    Bytes[0]:=AnsiChar(B shr 8);
    Bytes[1]:=AnsiChar(B and 255);
    if (GetUnicode(@Bytes[0],2,M,@W[0])<>1) or (W[0]<>U) then Halt(5);
  end;
end;"""
            names.extend(n for n in sorted(units) if n.startswith('cp') and n not in names)
            body = tables(units)
        else:
            body = declarations = ''
        covered.update(probe(sdk, mode, group, names, out, body=body, declarations=declarations))
    missing = set(files) - covered
    if missing:
        raise SystemExit('missing: ' + str(sorted(missing)))
    for name in sorted(units):
        print(mode or 'product', units[name].parent.name, name, 'interface_procs', counts[name])
    print(mode or 'product', len(units), 'loaded, interface procs', sum(counts.values()))
    return sorted(units)


if __name__ == '__main__':
    start = time.monotonic()
    sdk = Path(sys.argv[1]).resolve()
    with tempfile.TemporaryDirectory(prefix='units-') as temp:
        out = Path(temp)
        result = []
        for mode, target in [('', 'lib/fpc'), ('ide', 'ide/fpc')]:
            dst = out / (mode or 'product')
            dst.mkdir()
            result.append(check(mode, sdk, target, dst))
        if result[0] != result[1] or len(result[0]) < 160:
            raise SystemExit('unexpected RTL inventories: ' + str(result))
    print('RTL_COVERED', len(result[0]), 'seconds', round(time.monotonic() - start, 2))
