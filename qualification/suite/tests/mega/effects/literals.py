"""Check installed PPU readers on successive constants with different encodings."""

import json
from pathlib import Path
import sys
import subprocess
import xml.etree.ElementTree as ET


def check_literals(compiler, config, work):
    work.mkdir()
    source = work / 'LiteralProbe.pas'
    source.write_text(
        """unit LiteralProbe;
{$codepage utf8}
interface
const
  S=UnicodeString('abc');
  C=#255;
  N=42;
  F=1.25;
  Bits=[0,65,127,128,255];
  U=High(QWord);
  I=-1;
  W=UInt128(1) shl 64;
  Huge=High(UInt128);
  Small=Low(Int128);
resourcestring
  R='Ж<&💎';
  Tail='after';
implementation
end.
""",
        encoding='utf-8',
    )
    subprocess.run(
        [compiler, '-n', '@' + str(config), '-B', '-vew', '-FU.', source], cwd=work, check=True, timeout=30
    )
    (unit,) = work.glob('*.ppu')
    dump = compiler.with_name('ppudump' + compiler.suffix)

    def read(fmt):
        return subprocess.check_output([dump, fmt, '-VISD', unit], cwd=work, timeout=30)

    (data,) = json.loads(read('-Fj'))
    values = {v['Name']: v.get('Value') for v in data['Interface'] if 'Name' in v}
    mask = sum(1 << n for n in (0, 65, 127, 128, 255))
    expected = dict(
        S='abc',
        C=255,
        N=42,
        F=1.25,
        R='Ж<&💎',
        Tail='after',
        I=-1,
        U=2**64 - 1,
        W=2**64,
        Huge=2**128 - 1,
        Small=-(2**127),
        Bits=mask.to_bytes(32, 'little').hex().upper(),
    )
    for name, value in expected.items():
        if values.get(name) != value:
            raise ValueError(f'JSON {name}={values.get(name)!r}, expected {value!r}')
    xml = ET.fromstring(read('-Fx'))
    texts = {node.text for node in xml.iter('value')}
    for name in ('R', 'Tail', 'Huge', 'Small', 'W'):
        if str(expected[name]) not in texts:
            raise ValueError('XML value lost: ' + name)
    print('PPU_LITERALS_OK')


if __name__ == '__main__':
    check_literals(*map(Path, sys.argv[1:]))
