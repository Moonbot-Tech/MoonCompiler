#!/usr/bin/env python3
"""Exercise both installed profiles and code shapes specific to the native port."""
import argparse
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
import os
import re

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
SMOKE = ROOT / 'qualification/suite/tests/smoke'


def run(cwd, *args, expect=None, timeout=120):
    proc = subprocess.run(args, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          errors='replace', timeout=timeout)
    if proc.returncode or (expect and expect not in proc.stdout):
        raise SystemExit(f'{args} exit={proc.returncode} expected={expect}\n{proc.stdout[-1600:]}')
    return proc.stdout


def build(cwd, compiler, source, *flags):
    cwd.mkdir(parents=True, exist_ok=True)
    run(cwd, compiler, '-vew', '-FU.', '-FE.', *flags, source)
    return cwd / source.stem


def profiles(work, sdk):
    code = work / 'profile.dpr'
    code.write_text("program profile; begin WriteLn('char=',SizeOf(Char));end.\n")
    for name, width in (('ide', 1), ('', 2)):
        folder = work / (name or 'unicode')
        compiler = sdk / name / 'bin/fpc'
        exe = build(folder, compiler, code)
        run(folder, exe, expect=f'char={width}')
        print(name or 'product', 'Char', width)
    # An earlier search directory must not be able to substitute the MM.
    (work / 'mormot.core.fpcx64mm.pas').write_text('{$fatal shadowed manager}\n')
    run(work, build(work, sdk / 'bin/fpc', code, '-B', '-Fu.'), expect='char=2')
    print('profiles and pinned manager OK')


def installed_tools(work, sdk):
    compiler = sdk / 'bin/fpc'
    units, = (sdk / 'lib/fpc').glob('*/units/aarch64-darwin')
    for unit in ('system', 'objpas', 'classes', 'sysutils', 'types', 'math', 'sysconst'):
        source = units / 'rtl' / (unit + '.ppu')
        raw = run(work, sdk / 'bin/ppudump', '-Fj', '-VISD', source)
        data, = json.loads(raw)
        if data['Name'].lower() != unit or not data['Interface']:
            raise SystemExit('missing interface for ' + unit)
        values = {v.get('Name'): v.get('Value') for v in data['Interface']}
        if unit == 'system':
            bounds = {v['Name']: (v['Low'], v['High']) for v in data['Interface']
                      if v.get('Type') == 'ord' and 'Name' in v}
            for name, bits in [('Int128', 128), ('UInt128', 128), ('Int64', 64), ('QWord', 64)]:
                signed = name.startswith('I')
                limit = 1 << (bits - int(signed))
                if bounds[name] != (-limit if signed else 0, limit - 1):
                    raise SystemExit(f'wrong {name} bounds {bounds[name]}')
        if unit == 'math':
            for name, expected in [('NaN', 'nan'), ('Infinity', '+inf'), ('NegInfinity', '-inf')]:
                if not isinstance(values[name], str) or values[name].lower() != expected:
                    raise SystemExit('invalid non-finite constant ' + name)
        if unit == 'sysconst' and values['SOutOfMemory'] != 'Out of memory':
            raise SystemExit('missing resource string')
    source = work / 'LiteralProbe.pas'
    source.write_text("unit LiteralProbe; {$codepage utf8} interface const S=UnicodeString('abc'); C=#255; N=42; F=1.25; "
                      "Bits=[65]; U=High(QWord); I=-1; W=UInt128(1) shl 64; "
                      "resourcestring R='Ж<&💎'; implementation end.\n", encoding='utf-8')
    build(work, compiler, source, '-B')
    unit, = [p for p in work.glob('*.ppu') if p.stem.lower() == 'literalprobe']
    data, = json.loads(run(work, sdk / 'bin/ppudump', '-Fj', '-VISD', unit))
    values = {v.get('Name'): v.get('Value') for v in data['Interface']}
    expected_values = dict(S='abc', C=255, N=42, F=1.25, R='Ж<&💎', I=-1, U=2**64-1, W=2**64,
                           Bits='00'*8 + '02' + '00'*23)
    for name, expected in expected_values.items():
        if values[name] != expected:
            raise SystemExit(f'wrong {name}={values[name]!r}')
    xml = ET.fromstring(run(work, sdk / 'bin/ppudump', '-Fx', '-VISD', unit))
    if expected_values['R'] not in [v.text for v in xml.iter('value')]:
        raise SystemExit('XML resource string lost')
    source = work / 'Pin.dpr'
    source.write_text("program Pin; begin WriteLn(SizeOf(Char)); end.\n")
    no_pin = subprocess.run([compiler, '-n', '-Fu' + str(units / 'rtl'), source], cwd=work,
                            text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=30)
    if not no_pin.returncode or 'requires an exact --pinned-unit mapping' not in no_pin.stdout:
        raise SystemExit('missing MM pin was not diagnosed: ' + no_pin.stdout[-400:])
    source.write_text('program Pin; var P: Pointer; begin GetMem(P,117); end.\n')
    run(work, build(work, compiler, source, '-B', '-gh'), expect='1 unfreed memory blocks : 117')
    aliases = ROOT / 'qualification/compiler-resource-case/resource_alias.py'
    run(work, sys.executable, '-B', aliases, compiler, expect='RESOURCE_PASS directory-link')
    print('SDK_TOOLS_PASS')


def verify_reports(folder, source, opt):
    mode = folder.name
    def check(condition, reason):
        if not condition:
            raise SystemExit(f'{source.name} {opt} {mode}: {reason}')

    transfer = source.stem == 'diagnostic_transfer'
    files = sorted(folder.glob('*.txt'))
    count = 3 if transfer else {'caught': 2, 'concurrent': 8, 'report-failure': 2}.get(mode, 1)
    check(len(files) == count, f'expected {count} reports, got {len(files)}')
    data = [path.read_text() for path in files]
    for item in data:
        check(item.startswith('MOON_DIAGNOSTIC_REPORT 1\n') and item.endswith('MOON_DIAGNOSTIC_END\n'),
              'truncated report')
        partial = mode == 'report-failure' and 'title=callback failure retained\n' in item
        check(f'complete={not partial}\n' in item and 'pc[$' in item, 'wrong completion status or missing frames')
        if not partial:
            check(not re.search(r'unwind_status=[^0]', item), 'unwind failed')
    text = '\n'.join(data)
    if transfer:
        by_title = {re.search(r'^title=(.*)$', item, re.M)[1]: item for item in data}
        check('hardware=False' in by_title['following software exception'], 'stale fault context')
        if mode != 'lifecycle':
            def evidence(title):
                item = by_title[title]
                return item[item.index('exception_address='):]
            check(evidence('origin') == evidence('delivered'), 'lost original exception')
            check(f"hardware={mode != 'queue-software'}" in by_title['delivered'], 'wrong exception type')
        return
    if mode in ('manual', 'busy-main', 'native-thread'):
        check(text.count('[thread ') >= 2, 'missing thread')
        marker = {'busy-main': 'MainBusyLeaf', 'native-thread': 'NativeWorker'}.get(mode, 'WorkerSpinLeaf')
        check(marker in text, 'missing ' + marker)
    if mode in ('deep', 'reusable'):
        check(text.count(' DeepRaise ') >= 40, 'truncated caller chain')
    if mode == 'software-external':
        check('hardware=False' in text, 'software exception classified as hardware')
    if mode == 'report-failure':
        check('application_data_error=' in text and 'title=next report works' in text, 'failed callback recovery')
    if mode == 'caught':
        frames = [re.findall(r'^pc\[(.+)\]', item, re.M) for item in data]
        check(frames[0] == frames[1] and 'original error → 42' in text, 'lost caught origin')
        check(any(' ' + name + ' ' in text for name in ('OriginLeaf', 'OriginParent', 'RunCaught')),
              'missing caught frame')
    if mode == 'hardware':
        check('hardware=True' in text and 'PC=$' in text, 'missing fault context')
        line, = [i for i, value in enumerate(source.read_text().splitlines(), 1) if 'Bad^ :=' in value]
        check(re.search(rf'HardwareLeaf.*{re.escape(source.name)}:{line}\b', text, re.I), 'wrong fault line')


def reports(work, compiler):
    for opt in ('-O-', '-O3'):
        flags = ['-dRELEASE'] if opt == '-O3' else []
        for name, modes, marker in (
                ('diagnostic_reports', 'hardware caught worker manual busy-main deep reusable concurrent '
                 'native-thread software-external report-failure', 'DIAGNOSTICS_TEST_PASS'),
                ('diagnostic_transfer', 'queue-hardware queue-software synchronize acquired lifecycle',
                 'DIAGNOSTIC_TRANSFER_PASS'),
                ('diagnostic_expected', 'empty rules filtered-av', 'EXPECTED_FILTER_PASS'),
                ('diagnostic_quota', 'normal failure', 'DIAGNOSTIC_QUOTA_PASS')):
            source = SMOKE / (name + '.pas')
            where = work / (name + opt)
            hooks = ['-dMOON_DIAGNOSTICS_TEST'] if name == 'diagnostic_quota' else []
            exe = build(where, compiler, source, *flags, *hooks)
            for mode in modes.split():
                folder = where / mode
                folder.mkdir()
                print(name, opt, mode, flush=True)
                if name in ('diagnostic_expected', 'diagnostic_quota'):
                    expected = 'DIAGNOSTIC_QUOTA_FAILURE_PASS' if mode == 'failure' else marker
                    run(folder, exe, folder, mode, '1', expect=expected)
                else:
                    run(folder, exe, mode, folder, '1', expect=marker)
                    verify_reports(folder, source, opt)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sdk', required=True, type=Path)
    parser.add_argument('--compat', action='store_true', help='run the VCL package suite')
    parser.add_argument('--tools', action='store_true', help='verify packaged SDK tools')
    args = parser.parse_args()
    sdk = args.sdk.resolve(strict=True)
    compiler = sdk / 'bin/fpc'
    os.environ['PATH'] = str(sdk / 'bin') + os.pathsep + os.environ['PATH']
    with tempfile.TemporaryDirectory(prefix='mc-arm64-') as tmp:
        work = Path(tmp)
        if args.tools:
            installed_tools(work, sdk)
            return
        if args.compat:
            test = ROOT / 'packages/vcl-compat/tests/testcompat.lpr'
            exe = build(work, compiler, test, '-n', '@' + str(sdk / 'etc/moon-base.cfg'),
                        '-dMOONCOMPILER_VANILLA_RUNTIME', '-B', '-O2', '-gw3', '-gl', '-Xg')
            log = run(work, exe, '--all', '--format=plain')
            totals = [int(n) for n in re.findall(r'Number of [^:]+:\s*(\d+)', log)]
            if len(totals) != 3 or totals[0] < 683 or totals[1:] != [0, 0]:
                raise SystemExit(log[-1000:])
            print('COMPAT_PASS', totals[0])
            return
        profiles(work, sdk)
        for source in sorted((HERE / 'tests').iterdir()):
            if source.suffix not in ('.dpr', '.pp'):
                continue
            for opt in ('-O-', '-O2', '-O3'):
                folder = work / (source.stem + opt)
                exe = build(folder, compiler, source, '-dRELEASE', opt)
                run(folder, exe)
            print(source.name, 'OK')
        reports(work, compiler)
        print('NATIVE_ARM64_PASS')


if __name__ == '__main__':
    main()
