"""Run the fast, shared Mega probes. Run strict checks in both the full suite and the focused replay."""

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
    'OpenArrayLifetime': 'OPEN_ARRAY_LIFETIME_PASS cases=22',
    'OpenArrayOwnership': 'case=8 ',
    'DateArg': 'date=45351',
    'ArrayEffects': 'ARRAY_EFFECTS_PASS 140',
    'OpenCleanup': 'OPEN_CLEANUP_PASS 26',
    'FinallyPaths': 'FINALLY_PATHS_PASS',
    'NestedAccess': 'NESTED_ACCESS_PASS',
    'NestedOffsets': 'NESTED_OFFSETS_PASS 2112',
    'CopyRetry': 'COPY_RETRY_PASS',
    'GuardMatrix': 'GUARD_UNIT_PASS',
    'GuardFailure': 'GUARD_FAILURE_PASS',
    'CopyArrayField': 'COPY_ARRAY_FIELD_PASS',
    'JsonCursor': 'JSON_CURSOR_PASS',
    'AtomicEffects': 'ATOMIC_EFFECTS_PASS 104',
    'LoopEffects': 'LOOP_EFFECTS_PASS 768',
}
KNOWN_RESULTS = {
    'plain_parameter': ['init=0 final=1 body=1'],
    'mixed_raising_finalize': [
        f'inline={mode} iteration={i} refs={i + 1}' for mode in range(2) for i in range(1, 4)
    ],
}
GENERATED = {'AtomicEffects': atomic_program, 'LoopEffects': loops_program, 'NestedOffsets': offsets_program}


def run_case(job):
    args, name, opt, marker = job
    work = args.output / (name + opt)
    work.mkdir()
    if name in GENERATED:
        source = work / (name + '.dpr')
        source.write_text('\n'.join(GENERATED[name]()) + '\n')
    else:
        directory = HERE.parents[1] / 'known' if name in KNOWN_RESULTS else HERE
        source = next(directory.glob(name + '.*'))
    flags = ['-n', '@' + str(args.config), '-B', '-FU.', '-FE.', opt]
    if name == 'JsonSuite':
        flags.extend(['-dMOONCOMPILER_VANILLA_RUNTIME', '-Fu' + str(ROOT / 'packages/vcl-compat/tests')])
    elif name == 'CopyArrayField' and opt == '-O-':
        flags.extend(['-dMOONCOMPILER_VANILLA_RUNTIME', '-gh'])
    elif opt != '-O-':
        flags.append('-dRELEASE')
    with (work / 'compile.log').open('wb') as log:
        result = subprocess.run(
            [args.compiler, *flags, source], cwd=work, stdout=log, stderr=subprocess.STDOUT, timeout=90
        )
    if result.returncode:
        raise ValueError(f'compile failed: {work}')
    exe = work / (name + ('.exe' if os.name == 'nt' else ''))
    params = ['--all', '--format=plain'] if name == 'JsonSuite' else []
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
    if '-gh' in flags and '0 unfreed memory blocks : 0' not in result.stdout:
        raise ValueError(f'missing clean heap report: {work}')
    if name in KNOWN_RESULTS and result.stdout.splitlines() != KNOWN_RESULTS[name]:
        raise ValueError(f'changed known boundary: {work} {result.stdout!r}')
    if name == 'GuardMatrix' and 'GUARD_MAIN_PASS' not in result.stdout:
        raise ValueError(f'missing main check: {work}')
    if name == 'JsonSuite':
        counts = list(map(int, re.findall(r'Number of [^:]+:\s*(\d+)', result.stdout)))
        if (
            len(counts) != 3
            or counts[0] < 455
            or counts[1:] != [0, 0]
            or 'TestCanWriteDispatch' not in result.stdout
            or 'TestWriterExampleOutput' not in result.stdout
            or 'TestCopyIntegerTokens' not in result.stdout
            or 'TestRootValues' not in result.stdout
            or 'TestSelectedContainer' not in result.stdout
            or 'TestPendingPair' not in result.stdout
            or 'TestRemovedPair' not in result.stdout
            or 'TestStringBytes' not in result.stdout
            or 'TestPairBytes' not in result.stdout
        ):
            raise ValueError(f'JSON tests {counts}: {work}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('compiler', type=Path)
    parser.add_argument('config', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument(
        '--findings', action='store_true', help='only run offset, lifetime and JSON regressions'
    )
    args = parser.parse_args()
    args.compiler = args.compiler.resolve(strict=True)
    args.config = args.config.resolve(strict=True)
    args.output = args.output.resolve()
    args.output.mkdir(parents=True)
    jobs = []
    for opt in ['-O-', '-O2', '-O3']:
        for name in KNOWN_RESULTS:
            jobs.append((args, name, opt, KNOWN_RESULTS[name][0]))
        for name, marker in MARKERS.items():
            if not args.findings or name in ('NestedOffsets', 'NestedAccess', 'ArrayEffects', 'OpenCleanup', 'FinallyPaths',
                                             'OpenArrayLifetime', 'CopyRetry', 'GuardMatrix', 'GuardFailure', 'CopyArrayField', 'JsonCursor'):
                jobs.append((args, name, opt, marker))
    jobs.append((args, 'JsonSuite', '-O2', 'TestRewindEveryToken'))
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
    if failures:
        raise SystemExit(1)


if __name__ == '__main__':
    main()
