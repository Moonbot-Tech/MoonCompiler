"""Check both arms, including the old high halves, against a sequential model."""
from itertools import product
import subprocess


VALUES = (0x12345678BADA5511, 0x77334455E0001111, 0xF002000011119999)
LOW = 0xffffffff
# Each assignment (destination, source, operation) observes earlier writes in that arm.
A, B, C = range(3)
COPY, NARROW, MEMORY, SIGNED, WORD, CONSTANT = range(6)
SOURCES = (
    (), ((A, B, COPY),), ((B, A, COPY),), ((A, C, COPY),), ((B, C, COPY),),
    ((A, A, NARROW),), ((A, B, NARROW),), ((B, A, NARROW),), ((B, B, NARROW),),
    ((A, A, MEMORY),), ((A, B, MEMORY),), ((B, A, MEMORY),), ((B, B, MEMORY),),
    ((A, B, NARROW), (B, C, COPY)), ((B, A, NARROW), (A, C, COPY)),
    ((A, C, COPY), (B, A, NARROW)), ((B, C, COPY), (A, B, NARROW)),
    ((A, C, NARROW), (B, A, NARROW)), ((B, C, NARROW), (A, B, NARROW)),
    ((A, A, NARROW), (B, B, NARROW), (C, C, NARROW)),
    ((C, 39, CONSTANT),), ((C, B, MEMORY), (A, 39, CONSTANT)),
    ((A, 0x98765432, CONSTANT), (A, A, NARROW), (A, B, NARROW)),
    ((A, 0x98765432, CONSTANT), (A, A, WORD)),
    ((A, C, MEMORY), (A, A, NARROW), (A, C, MEMORY)),
    ((B, B, NARROW), (A, B, SIGNED)), ((C, A, NARROW), (A, C, SIGNED)),
)


def arm(ops):
    values = list(VALUES)
    code = []
    for dst, src, kind in ops:
        if kind == CONSTANT:
            expr, value = f'${src:x}', src
        else:
            name = 'ABC'[src]
            expr = (name, f'Cardinal({name})', f'PCardinal(@{name})^',
                    f'QWord(LongInt({name}))', f'Word({name})')[kind]
            value = values[src] if kind == COPY else values[src] & LOW
            if kind == WORD:
                value &= 0xffff
            if kind == SIGNED and value >= 1 << 31:
                value |= LOW << 32
        code.append(f'{"ABC"[dst]}:={expr};')
        values[dst] = value
    return ' '.join(code), values


def generate(root):
    lines = ['program conditional_width;', '{$mode delphi}{$Q-}{$R-}']
    args = ','.join(f'QWord(${v:x})' for v in VALUES)
    calls, expected = [], []
    for abi, left, right, result in product(('ms_abi_default', 'sysv_abi_default'), SOURCES, SOURCES, ('A', 'B', 'A xor B xor C')):
        if left == right:
            continue
        first, a = arm(left)
        second, b = arm(right)
        name = f'F{len(calls) // 2}'
        body = f'if Take then begin {first} end'
        if second:
            body += f' else begin {second} end'
        lines += [f'function {name}(A,B,C:QWord; Take:Boolean):QWord; {abi}; noinline;',
                  f'begin {body}; Result:={result}; end;']
        for take, values in ((True, a), (False, b)):
            calls.append(f'Writeln({name}({args},{take}));')
            expected.append((name, take, values[0] if result == 'A' else values[1] if result == 'B'
                             else values[0] ^ values[1] ^ values[2]))
    # Bound the size of the calling procedures, independently of the number of forms.
    runs = []
    for i in range(0, len(calls), 64):
        runs.append(f'Run{i};')
        lines += [f'procedure Run{i}; begin', *calls[i:i+64], 'end;']
    source = root / 'conditional_width.pas'
    source.write_text('\n'.join(lines + ['begin', *runs, 'end.']) + '\n')
    return source, expected


def check(exe, expected):
    rows = subprocess.check_output([str(exe)], cwd=exe.parent, text=True, timeout=30).splitlines()
    if len(rows) != len(expected):
        raise RuntimeError(f'{exe}: {len(rows)} results, expected {len(expected)}')
    bad = [(name, take, n, r) for (name, take, n), r in zip(expected, rows) if r != str(n)]
    if bad:
        raise RuntimeError(f'{exe}: {len(bad)} failures (function, branch, expected, actual): {bad[:4]}')
