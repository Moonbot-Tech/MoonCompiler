"""Run the fast, shared Mega probes. Keep unaccepted findings reproducible separately."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import os
from pathlib import Path
import re
import subprocess
import time

from generate import atomic_program, loops_program, offsets_program
from literals import check_literals

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[4]
MARKERS = {
    'CheckAtomic': 'ATOMIC_OK',
    'AtomicOperands': 'ATOMIC_OPERANDS_PASS',
    'LocalSuc': 'LOCAL_CAS_OK',
    'CdeclLeaks': 'cdecl=1 alloc=1 calls=1 freed=1 original=0',
    'SliceCopy': 'errors=0 low=8 high=8',
    'OpenArrayOrder': 'nested order=4567 alive=0',
    'OpenArrayLifetime': 'OPEN_ARRAY_LIFETIME_PASS cases=17',
    'OpenArrayOwnership': 'case=8 ',
    'DateArg': 'date=45351',
    'ArrayEffects': 'ARRAY_EFFECTS_PASS 94',
    'AtomicEffects': 'ATOMIC_EFFECTS_PASS 104',
    'LoopEffects': 'LOOP_EFFECTS_PASS 768',
}
GENERATED = {'AtomicEffects': atomic_program, 'LoopEffects': loops_program, 'NestedOffsets': offsets_program}


def run_case(job):
    args, name, opt, params, marker = job
    work = args.output / (name + opt)
    work.mkdir()
    if name in GENERATED:
        source = work / (name + '.dpr')
        source.write_text('\n'.join(GENERATED[name]()) + '\n')
    else:
        source = next(HERE.glob(name + '.*'))
    flags = ['-n', '@' + str(args.config), '-B', '-FU.', '-FE.', opt]
    if name == 'JsonSuite':
        flags.extend(['-dMOONCOMPILER_VANILLA_RUNTIME', '-Fu' + str(ROOT / 'packages/vcl-compat/tests')])
    elif opt != '-O-':
        flags.append('-dRELEASE')
    with (work / 'compile.log').open('wb') as log:
        result = subprocess.run(
            [args.compiler, *flags, source], cwd=work, stdout=log, stderr=subprocess.STDOUT, timeout=90
        )
    if result.returncode:
        raise ValueError(f'compile failed: {work}')
    exe = work / (name + ('.exe' if os.name == 'nt' else ''))
    result = subprocess.run(
        [exe, *params],
        cwd=work,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        errors='replace',
        timeout=15,
    )
    (work / 'result.txt').write_text(result.stdout, encoding='utf-8')
    if result.returncode or marker not in result.stdout:
        raise ValueError(f'{work} exit={result.returncode}: {result.stdout[-500:]}')
    if name in ('ArrayEffects', 'JsonCursor', 'NestedOffsets'):
        for line in result.stdout.splitlines():
            if line.startswith('KNOWN '):
                print(opt, line)
    if name == 'JsonSuite':
        counts = list(map(int, re.findall(r'Number of [^:]+:\s*(\d+)', result.stdout)))
        if (
            len(counts) != 3
            or counts[0] < 448
            or counts[1:] != [0, 0]
            or 'TestCanWriteDispatch' not in result.stdout
            or 'TestWriterExampleOutput' not in result.stdout
        ):
            raise ValueError(f'JSON tests {counts}: {work}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('compiler', type=Path)
    parser.add_argument('config', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument(
        '--findings', action='store_true', help='strict replay of the open offset, lifetime and JSON defects'
    )
    args = parser.parse_args()
    args.compiler = args.compiler.resolve(strict=True)
    args.config = args.config.resolve(strict=True)
    args.output = args.output.resolve()
    args.output.mkdir(parents=True)
    jobs = []
    for opt in ['-O-', '-O2', '-O3']:
        mode = 'debug' if opt == '-O-' else 'optimized'
        jobs.append((args, 'NestedOffsets', opt, [] if args.findings else [mode], 'NESTED_OFFSETS_PASS 2112'))
        jobs.append((args, 'JsonCursor', opt, [] if args.findings else ['known'], 'JSON_CURSOR_PASS'))
        if args.findings:
            jobs.extend(
                [
                    (args, 'CopyRetry', opt, [], 'COPY_RETRY_PASS'),
                    (args, 'ArrayEffects', opt, ['nested-finalize'], 'NESTED_FINALIZE_PASS'),
                ]
            )
        else:
            jobs.extend((args, name, opt, [], marker) for name, marker in MARKERS.items())
            jobs.append((args, 'CopyRetry', opt, ['controls'], 'COPY_RETRY_PASS'))
    if not args.findings:
        jobs.append((args, 'JsonSuite', '-O2', ['--all', '--format=plain'], 'TestRewindEveryToken'))
    failures = 0
    start = time.monotonic()
    if not args.findings:
        check_literals(args.compiler, args.config, args.output / 'literals')
    with ThreadPoolExecutor(3) as pool:
        for future in [pool.submit(run_case, job) for job in jobs]:
            try:
                future.result()
            except (ValueError, subprocess.TimeoutExpired) as ex:
                print(ex)
                failures += 1
    print(
        f'Mega effects: {len(jobs)} programs, {failures} failures, '
        f'wall including builds {time.monotonic() - start:.2f}s'
    )
    if not args.findings:
        print('Open offset, record and JSON regressions have a strict --findings run.')
    if failures:
        raise SystemExit(1)


if __name__ == '__main__':
    main()
