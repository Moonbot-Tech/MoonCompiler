"""Generate short Pascal calculations and check every result outside the program."""

import argparse
import math
import operator
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from functools import lru_cache
from itertools import product
from pathlib import Path
from random import Random

from compositions import COMPOSITIONS
from consumers import CONSUMERS
from horizons import HORIZONS
from lifetimes import LIFETIMES
from observations import OBSERVATIONS
from known import known_rows
from programs import generated


@dataclass(frozen=True)
class Ordinal:
    name: str
    bits: int
    signed: bool

    def unsigned(self):
        return next(t for t in TYPES if t.bits == self.bits and not t.signed)

    def cast(self, value):
        value %= 1 << self.bits
        if self.signed and value >= 1 << (self.bits - 1):
            value -= 1 << self.bits
        return value


TYPES = [
    Ordinal("ShortInt", 8, True), Ordinal("Byte", 8, False),
    Ordinal("SmallInt", 16, True), Ordinal("Word", 16, False),
    Ordinal("Integer", 32, True), Ordinal("Cardinal", 32, False),
    Ordinal("Int64", 64, True), Ordinal("UInt64", 64, False),
]
I8, U8, I16, U16, I32, U32, I64, U64 = TYPES


@lru_cache(None)
def samples(t):
    sign = 1 << (t.bits - 1)
    return [(t.cast(a), t.cast(b), shift) for a, b, shift in (
        (0, 1, 0), (1, 1, 1), (-1, 1, 2), (-2, -3, 3), (7, 2, 4),
        (31, 17, 5), (255, 3, 6), (257, 7, 7), (-256, -5, 1), (-64, 7, 7),
        (sign - 1, 1, t.bits - 1), (sign, 3, t.bits - 2), (sign + 1, -1, 2),
        (0x7FFF_FFFF, 65537, 3), (0x1_0000_0001, -129, 4),
        (0xF04A_DC12_8729_A563, 0x1020_3041, t.bits // 2),
        (2**24 + 1, 2, 3), (2**53 + 1, 2, 2), (2**63 + 2**39 + 1, -3, 5),
    )]


def literals(values):
    return ", ".join("UInt64($%X)" % U64.cast(v) for v in values)


def steps(t):
    """Update a cursor, sequence number or bit field, then consume it immediately."""
    yield from transitions(t, [
        ("Inc(X)", lambda x, b, k: x + 1),
        ("Dec(X)", lambda x, b, k: x - 1),
        ("Inc(X, B)", lambda x, b, k: x + b),
        ("Dec(X, B)", lambda x, b, k: x - b),
        ("X := X xor B", lambda x, b, k: x ^ b),
        ("X := X or B", lambda x, b, k: x | b),
        ("X := X and B", lambda x, b, k: x & b),
        ("X := X * B", lambda x, b, k: x * b),
        ("X := X * 3 + 1", lambda x, b, k: x * 3 + 1),
        ("X := not X", lambda x, b, k: ~x),
        ("X := X + X", lambda x, b, k: x * 2),
        ("X := B - X", lambda x, b, k: b - x),
    ])


def shifts(t):
    # A top-level var parameter can compile differently from the nested indexed updates.
    if t in (I16, U16):
        left = t == U16
        value, answer = (3, 12) if left else (-7, 16382)
        expression = "X shl K" if left else "Word(X) shr K"
        results = [(t.cast(a << k) if left else U16.cast(a) >> k, answer) for a, _, k in samples(t)]
        yield f"""procedure Scale{t.name}(var X: {t.name}; K: Integer);
begin
  X := {expression};
end;

procedure Form(A, B: {t.name}; K: Integer);
var
  Example: {t.name};
begin
  Example := {value};
  Scale{t.name}(Example, 2);
  Scale{t.name}(A, K);
  Emit(A, Example);
end;""", results

    width = t.bits
    unsigned = t.unsigned()
    value = f"{unsigned.name}(X)"
    yield from transitions(t, [
        ("X := X shl K", lambda x, b, k: x << k),
        (f"X := {value} shr K", lambda x, b, k: unsigned.cast(x) >> k),
        ("X := X shl 3", lambda x, b, k: x * 8),
        (f"X := {value} shr 3", lambda x, b, k: unsigned.cast(x) // 8),
        (f"X := (X shl K) or ({value} shr ({width} - K))",
         lambda x, b, k: (x << k) | (unsigned.cast(x) >> (width - k))),
        (f"X := ({value} shr K) or (X shl ({width} - K))",
         lambda x, b, k: (unsigned.cast(x) >> k) | (x << (width - k))),
    ])


def transitions(t, changes):
    name = t.name
    tests = [
        ("X = 0", lambda x, b: x == 0),
        ("X <> 0", lambda x, b: x != 0),
        ("X < B", lambda x, b: x < b),
        ("X >= B", lambda x, b: x >= b),
        ("X > 0", lambda x, b: x > 0),
        ("X <= 1", lambda x, b: x <= 1),
        ("Odd(X)", lambda x, b: x % 2 != 0),
        ("(X and 7) <> 0", lambda x, b: x % 8 != 0),
        ("(X and 255) = 0", lambda x, b: x % 256 == 0),
        ("(X and B) = B", lambda x, b: (x & b) == b),
        ("ShortInt(X) < 0", lambda x, b: x % 256 >= 128),
        ("Byte(X) = Byte(B)", lambda x, b: x % 256 == b % 256),
    ]
    uses = [
        "If C then Inc(R);",
        "R := Ord(C);",
        "If not (C) then Exit;\n  R := 1;",
        "case Ord(C) of\n    0: R := 0;\n    1: R := 1;\n  end;",
        "R := Bits[C];",
    ]
    # Rotate storage and use so each operation sees every storage kind and every consumer.
    storage = [
        ("X", f"var X: {name}", "Row.Value"),
        ("Row.Value", f"var Row: T{name}Row", "Row"),
        ("Cells[Index]", f"var Cells: T{name}Cells; Index: Integer", "Cells, 1"),
        ("P^", f"P: P{name}Cell", "@Row.Value"),
    ]
    k = TYPES.index(t)
    for i, (update, change) in enumerate(changes):
        for j, (condition, test) in enumerate(tests):
            use = uses[(i + j + k) % len(uses)].replace("C", condition)
            slot, args, call = storage[(i + 3 * j + k) % len(storage)]
            body = (update + ";\n  " + use).replace("X", slot).replace("\n", "\n  ")
            if slot == "Cells[Index]":
                local, target = f"Cells: T{name}Cells", "Cells[1]"
            else:
                local, target = f"Row: T{name}Row", "Row.Value"
            expected = []
            for a, b, shift in samples(t):
                x = t.cast(change(a, b, shift))
                expected.append((x, test(x, b)))
            yield f"""procedure Form(A, B: {name}; K: Integer);
var
  {local};
  R: Integer;
  procedure Step({args}; B: {name}; K: Integer; var R: Integer);
  begin
    {body}
  end;
begin
  {target} := A;
  R := 0;
  Step({call}, B, K, R);
  Emit({target}, R);
end;""", expected

def split(t):
    """Page and offset, with truncation towards zero even for negative positions."""
    name = t.name
    divisors = ["B", 2, 3, 7, 10, 31, 64, 127, 256, 1000, 65537, 10**9, 2**31 + 1, 2**32, 2**63 + 5]
    if t.signed:
        divisors += [-2, -7, -16, -1000]
    for d in divisors:
        if d != "B" and d != t.cast(d):
            continue
        divisor = "B" if d == "B" else f"{name}({d})"
        for body, oracle in [
            ("Q := A div D;\n  R := A mod D;", lambda q, r, b, k: (q, r)),
            ("R := A mod D;\n  Q := A div D;", lambda q, r, b, k: (q, r)),
            ("Q := A div D;\n  R := A - Q * D;", lambda q, r, b, k: (q, r)),
            ("R := A mod D;\n  Q := (A - R) div D;", lambda q, r, b, k: (q, r)),
            ("Q := A div D;\n  R := A mod D;\n  If R <> 0 then Inc(Q);",
             lambda q, r, b, k: (q + (r != 0), r)),
            ("Q := (A div D) * B + (A mod D);\n  R := (A mod D) shl K;",
             lambda q, r, b, k: (q * b + r, r << k)),
        ]:
            results = []
            for a, b, shift in samples(t):
                den = b if d == "B" else d
                q = abs(a) // abs(den)
                if (a < 0) != (den < 0):
                    q = -q
                x, y = oracle(q, a - q * den, b, shift)
                results.append((t.cast(x), t.cast(y)))
            yield f"""procedure Form(A, B: {name}; K: Integer);
var
  Q, R: {name};
begin
  {body.replace('D', divisor)}
  Emit(Q, R);
end;""", results


def convert(t):
    """Compute in the input width, cast into a field and widen for its consumer."""
    u = t.unsigned()
    sources = [
        ("A", lambda a, b, k: a),
        ("A + B", lambda a, b, k: a + b),
        ("B - A", lambda a, b, k: b - a),
        ("A * B", lambda a, b, k: a * b),
        ("A xor B", lambda a, b, k: a ^ b),
        ("A shl K", lambda a, b, k: a << k),
        (f"{u.name}(A) shr K", lambda a, b, k: u.cast(a) >> k),
        ("not A", lambda a, b, k: ~a),
        ("(A and B) or (A shl K)", lambda a, b, k: (a & b) | (a << k)),
        ("A * 5 + B * 3", lambda a, b, k: a * 5 + b * 3),
        ("(A and not B) - 1", lambda a, b, k: (a & ~b) - 1),
        ("A + Ord(A < B)", lambda a, b, k: a + (a < b)),
    ]
    for dst in TYPES:
        consumers = [
            ("Y := Int64(V) * 11 - Int64(B);", lambda v, b, k: v * 11 - b),
            ("Y := Int64(V) xor Int64(B);", lambda v, b, k: v ^ b),
            ("Y := Int64(V) shr K;", lambda v, b, k: U64.cast(v) >> k),
            ("Y := Int64(Byte(V)) + (Int64(V) shl 3);", lambda v, b, k: v % 256 + v * 8),
            (f"If V < {dst.name}(B) then Y := Int64(V) else Y := Int64(B);",
             lambda v, b, k: v if v < dst.cast(b) else b),
            ("Y := Int64(V) + Ord(Int64(V) < 0);", lambda v, b, k: v + (I64.cast(v) < 0)),
        ]
        for (source, compute), (body, observe) in product(sources, consumers):
            results = []
            for a, b, k in samples(t):
                v = dst.cast(t.cast(compute(a, b, k)))
                results.append((v, observe(v, b, k)))
            yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  Row: T{dst.name}Row;
  Y: Int64;
begin
  Row.Value := {dst.name}({t.name}({source}));
  {body.replace("V", "Row.Value")}
  Emit(Row.Value, Y);
end;""", results


def stream(t):
    """Running totals and bit histories over a short batch, with data-dependent exits."""
    values = [3, -1, 7, 255, 65537, -128, 5]
    loops = [
        ("for I := 0 to 6 do begin", "end;", range(7)),
        ("for I := 6 downto 0 do begin", "end;", range(6, -1, -1)),
        ("I := -1;\n  while I < 6 do begin\n    Inc(I);", "end;", range(7)),
        ("I := 7;\n  repeat\n    Dec(I);", "until I = 0;", range(6, -1, -1)),
    ]
    updates = [
        ("Inc(X, D);", lambda x, d, b, k: x + d),
        ("Dec(X, D);", lambda x, d, b, k: x - d),
        ("X := X xor D;", lambda x, d, b, k: x ^ d),
        ("X := X * B + D;", lambda x, d, b, k: x * b + d),
        ("X := (X shl K) or D;", lambda x, d, b, k: (x << k) | d),
        ("If D > X then X := D;", lambda x, d, b, k: max(x, d)),
        ("If X > D then Dec(X, B) else Inc(X, B);", lambda x, d, b, k: x - b if x > d else x + b),
        ("X := X + (D and B) - (D and not B);", lambda x, d, b, k: x + (d & b) - (d & ~b)),
    ]
    filters = [
        ("X = 0", lambda x, b, d: x == 0),
        ("X > B", lambda x, b, d: x > b),
        ("Odd(X)", lambda x, b, d: x % 2 != 0),
        ("Byte(X) = 0", lambda x, b, d: x % 256 == 0),
        ("(X and D) <> 0", lambda x, b, d: x & d != 0),
        ("(X >= B) and (D <> B)", lambda x, b, d: x >= b and d != b),
        ("(X = D) or ((X xor D) < B)", lambda x, b, d: x == d or (x ^ d) < b),
    ]
    for i, (update, advance) in enumerate(updates):
        for j, (condition, test) in enumerate(filters):
            z = TYPES.index(t)
            start, stop, order = loops[(i + 3 * j + z) % len(loops)]
            action = ("Inc(Hits)", "Continue", "Break")[(i + j + z) % 3]
            results = []
            for a, b, k in samples(t):
                x = a
                hits = 1
                for index in order:
                    d = t.cast(values[index])
                    x = t.cast(advance(x, d, b, k))
                    hits *= 2
                    if test(x, b, d):
                        if action == "Break":
                            break
                        if action == "Continue":
                            continue
                        hits += 1
                    x = t.cast(x + b)
                results.append((x, hits))
            yield f"""procedure Form(A, B: {t.name}; K: Integer);
const
  Data: array[0..6] of Integer = ({', '.join(map(str, values))});
var
  I, Hits: Integer;
  X, D: {t.name};
begin
  X := A;
  Hits := 1;
  {start}
    D := {t.name}(Data[I]);
    {update}
    Hits := Hits * 2;
    If {condition} then {action};
    Inc(X, B);
  {stop}
  Emit(X, Hits);
end;""", results


def pricing(t):
    """Half- and quarter-unit amounts. All intermediates fit Single and 1/10000."""
    operations = [
        ("X + Y", lambda x, y: x + y),
        ("X - Y", lambda x, y: x - y),
        ("X * Y", lambda x, y: x * y),
        ("(X + Y) / 2", lambda x, y: (x + y) / 2),
        ("X + (Y - X) / 4", lambda x, y: (3 * x + y) / 4),
        ("Y - X * Y", lambda x, y: y * (1 - x)),
        ("Abs(X - Y)", lambda x, y: abs(x - y)),
        ("-X + Y * 3", lambda x, y: 3 * y - x),
        ("X - Round(Y)", lambda x, y: x - round(y)),
        ("Trunc(X) + Y", lambda x, y: int(x) + y),
    ]
    uses = [
        ("Round(Z)", lambda z, x: round(z)),
        ("Trunc(Z)", lambda z, x: int(z)),
        ("Trunc(Frac(Z) * 16)", lambda z, x: (z - int(z)) * 16),
        ("Ord(Z <= X)", lambda z, x: z <= x),
        ("Round(Abs(Z))", lambda z, x: round(abs(z))),
    ]
    for j, real in enumerate(("Single", "Double", "Currency")):
        for i, (formula, compute) in enumerate(operations):
            consumer, observe = uses[(i + j + TYPES.index(t)) % len(uses)]
            results = []
            for a, b, _ in samples(t):
                x = I16.cast(a) / 4
                y = I8.cast(b) / 2
                z = compute(x, y)
                results.append((int(z * 16), int(observe(z, x))))
            yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  X, Y, Z: {real};
begin
  X := SmallInt(A) / 4;
  Y := ShortInt(B) / 2;
  Z := {formula};
  Emit(Trunc(Z * 16), {consumer});
end;""", results


def checked(t):
    """Differentiate overflow of the wide expression from a rejected narrow store."""
    wide = I64 if t.signed else U64
    operations = [
        ("L + R", lambda a, b: a + b),
        ("L - R", lambda a, b: a - b),
        ("R - L", lambda a, b: b - a),
        ("L * R", lambda a, b: a * b),
        ("L * L", lambda a, b: a * a),
        ("L + 1", lambda a, b: a + 1),
        ("L - 1", lambda a, b: a - 1),
    ]
    for expression, compute in operations:
        results = []
        for a, b, _ in samples(t):
            value = compute(a, b)
            if value != wide.cast(value):
                results.append((17, 1))
            elif value != t.cast(value):
                results.append((17, 2))
            else:
                results.append((value, 0))
        yield f"""{{$Q+}}{{$R+}}
procedure Form(A, B: {t.name}; K: Integer);
var
  L, R: {wide.name};
  Status: Integer;
  Row: T{t.name}Row;
begin
  L := A;
  R := B;
  Row.Value := 17;
  Status := 0;
  try
    Row.Value := {expression};
  except
    on EIntOverflow do Status := 1;
    on ERangeError do Status := 2;
  end;
  Emit(Int64(Row.Value), Status);
end;
{{$Q-}}{{$R-}}""", results


def rolling(t):
    """Streaming metrics over a circular history. Rebuild every window in Python."""
    metrics = [
        ("Score := Count * Squares - Sum * Sum;",
         lambda xs: sum((x - y) ** 2 for i, x in enumerate(xs) for y in xs[:i])),
        ("""Score := 0;
    for J := 0 to Count - 1 do
      Inc(Score, Abs(Count * Buffer[J] - Sum));""",
         lambda xs: sum(abs(len(xs) * x - sum(xs)) for x in xs)),
        ("""Minimum := Buffer[0];
    Maximum := Minimum;
    for J := 1 to Count - 1 do begin
      If Buffer[J] < Minimum then Minimum := Buffer[J];
      If Buffer[J] > Maximum then Maximum := Buffer[J];
    end;
    Score := Maximum - Minimum;""", lambda xs: max(xs) - min(xs)),
        ("""Score := 0;
    for J := 0 to Count - 1 do
      If Buffer[J] * Count >= Sum then Inc(Score, Buffer[J]);""",
         lambda xs: sum(x for x in xs if x * len(xs) >= sum(xs))),
    ]
    for size in (2, 3, 4, 7):
        for pos, (body, metric) in enumerate(metrics):
            head = ("Head := (Head + 1) mod Capacity;" if pos % 2 == 0
                    else "Inc(Head);\n    If Head = Capacity then Head := 0;")
            results = []
            for a, b, k in samples(t):
                xs, scores = [], []
                for i in range(13):
                    x = I16.cast(a + b * i + k * i * i)
                    if x == 0:
                        continue
                    xs.append(x)
                    scores.append(metric(xs[-size:]))
                results.append((sum(scores), max(scores, default=0)))
            yield f"""procedure Form(A, B: {t.name}; K: Integer);
const
  Capacity = {size};
var
  Buffer: array[0..Capacity - 1] of Integer;
  I, J, Head, Count, X, Minimum, Maximum: Integer;
  Sum, Squares, Score, Total, Peak: Int64;

  procedure Replace(var Cell: Integer; Sample: Integer);
  begin
    Inc(Sum, Sample - Cell);
    Squares := Squares + Int64(Sample) * Sample - Int64(Cell) * Cell;
    Cell := Sample;
  end;

begin
  FillChar(Buffer, SizeOf(Buffer), 0);
  Head := 0;
  Count := 0;
  Sum := 0;
  Squares := 0;
  Total := 0;
  Peak := Low(Int64);
  for I := 0 to 12 do begin
    X := SmallInt(A + B * I + K * I * I);
    If X = 0 then Continue;
    Replace(Buffer[Head], X);
    {head}
    If Count < Capacity then Inc(Count);
    {body}
    Total := Total + Score;
    If Score > Peak then Peak := Score;
  end;
  If Count = 0 then Peak := 0;
  Emit(Total, Peak);
end;""", results


def orders(t):
    """Sort and fill a small order book. Check against individual units at each price."""
    for reverse in (False, True):
        comparator = "<" if reverse else ">"
        for charge in (0, 13, 175, 2500):
            for use_limit in (False, True):
                gate = "If Ask.Price > Limit then Continue;" if use_limit else ""
                results = []
                for a, b, k in samples(t):
                    units = []
                    for i in range(8):
                        price = 1 + ((a >> (i * 8)) & 255)
                        qty = 1 + ((b >> (i * 8)) & 15)
                        if not use_limit or price <= 93 + k:
                            units.extend([price] * qty)
                    selected = sorted(units, reverse=reverse)[:9 + k]
                    cost = sum(selected)
                    fees = sum((p * charge + 9999) // 10000 for p in selected)
                    results.append((cost + fees, 9 + k - len(selected)))
                yield f"""procedure Form(A, B: {t.name}; K: Integer);
type
  TOffer = packed record
    Stock: Byte;
    Price: Integer;
  end;
var
  Offers: array[0..7] of TOffer;
  Ask: TOffer;
  I, J, Need, Limit, Take, Total: Integer;
begin
  for I := 0 to High(Offers) do begin
    Ask.Price := 1 + Byte(UInt64(A) shr (I * 8));
    Ask.Stock := 1 + (Byte(UInt64(B) shr (I * 8)) and 15);
    J := I;
    while (J > 0) and (Offers[J-1].Price {comparator} Ask.Price) do begin
      Offers[J] := Offers[J-1];
      Dec(J);
    end;
    Offers[J] := Ask;
  end;
  Need := 9 + K;
  Limit := 93 + K;
  Total := 0;
  for Ask in Offers do begin
    {gate}
    Take := Ask.Stock;
    If Need < Take then Take := Need;
    Inc(Total, Take * (Ask.Price + (Ask.Price * {charge} + 9999) div 10000));
    Dec(Need, Take);
    If Need = 0 then Break;
  end;
  Emit(Total, Need);
end;""", results


def packets(t):
    """Variable-length integer encoding. Report all sixteen bytes including unused space."""
    sources = [
        ("UInt64(A)", lambda a, b: a),
        ("UInt64(A) + UInt64(B)", lambda a, b: a + b),
        ("(UInt64(A) shl 1) xor UInt64(-Ord(Int64(A) < 0))",
         lambda a, b: 2 * I64.cast(a) if I64.cast(a) >= 0 else -1 - 2 * I64.cast(a)),
        ("(UInt64(Cardinal(B)) shl 32) or Cardinal(A)", lambda a, b: b * 2**32 + a % 2**32),
    ]
    for source, compute in sources:
        for width in (4, 5, 6, 7):
            for reverse in (False, True):
                results = []
                for a, b, _ in samples(t):
                    x = U64.cast(compute(a, b))
                    data = []
                    while True:
                        x, digit = divmod(x, 2**width)
                        data.append(digit)
                        if x == 0:
                            break
                    if reverse:
                        data.reverse()
                    data[:-1] = [d + 128 for d in data[:-1]]
                    results.append((int.from_bytes(data[:8], "little"), int.from_bytes(data[8:], "little")))
                write = "Bytes[Count] := Digit;"
                if reverse:
                    write = """If Count > 0 then Move(Bytes[0], Bytes[1], Count);
    Bytes[0] := Digit;"""
                more = "Count <> 0" if reverse else "X <> 0"
                yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  Bytes: array[0..15] of Byte;
  Count: Integer;
  Digit: Byte;
  X, First, Last: UInt64;
begin
  FillChar(Bytes, SizeOf(Bytes), 0);
  X := {source};
  Count := 0;
  repeat
    Digit := X and {2**width - 1};
    X := X shr {width};
    If {more} then Digit := Digit or 128;
    {write}
    Inc(Count);
  until (X = 0) or (Count = Length(Bytes));
  Move(Bytes[0], First, 8);
  Move(Bytes[8], Last, 8);
  Emit(First, Last);
end;""", results


def meters(t):
    """State shared by successive callbacks. Observe every decision and final balance."""
    changes = [
        ("Inc(Value)", lambda x, b: x + 1),
        ("Dec(Value)", lambda x, b: x - 1),
        ("Inc(Value, Delta)", lambda x, b: x + b),
        ("Dec(Value, Delta)", lambda x, b: x - b),
        ("Value := Value xor Delta", lambda x, b: x ^ b),
        ("Value := Value + Value", lambda x, b: x * 2),
    ]
    tests = [
        ("Value = 0", lambda x, b: x == 0),
        ("Value > Delta", lambda x, b: x > b),
        ("(Value and 3) = 0", lambda x, b: x % 4 == 0),
        ("(Value and 255) = 0", lambda x, b: x % 256 == 0),
        ("(Value and 65535) <> 0", lambda x, b: x % 65536 != 0),
        ("Byte(Value) = Byte(Delta)", lambda x, b: x % 256 == b % 256),
    ]
    for i, (update, change) in enumerate(changes):
        for j, (condition, test) in enumerate(tests):
            indirect = (i + j + TYPES.index(t)) % 2
            dispatch = " virtual;" if indirect else ""
            if indirect:
                condition = condition.replace("Value", "Reading")
            results = []
            for x, b, k in samples(t):
                history = 0
                for index in range(9):
                    delta = t.cast(b + index * k)
                    x = t.cast(change(x, delta))
                    history = 2 * history + test(x, delta)
                results.append((x, history))
            yield f"""type
  TCounter_ID = class
    Value: {t.name};
    History: Integer;
    function ReadValue: {t.name};
    property Reading: {t.name} read ReadValue;
    procedure Tick(Delta: {t.name});{dispatch}
  end;

function TCounter_ID.ReadValue: {t.name};
begin
  Result := Value;
end;

procedure TCounter_ID.Tick(Delta: {t.name});
begin
  History := History * 2;
  {update};
  If {condition} then Inc(History);
end;

procedure Form(A, B: {t.name}; K: Integer);
var
  Counter: TCounter_ID;
  I: Integer;
begin
  Counter := TCounter_ID.Create;
  try
    Counter.Value := A;
    for I := 0 to 8 do Counter.Tick({t.name}(B + I * K));
    Emit(Counter.Reading, Counter.History);
  finally
    Counter.Free;
  end;
end;""", results


def real_bits(x, fraction_bits, exponent_bits):
    """Encode an integer using round-to-nearest-even, without a floating intermediary."""
    if not x:
        return 0
    magnitude = abs(x)
    exponent = magnitude.bit_length() - 1
    step = 1 << exponent
    mantissa, residue = divmod(magnitude << fraction_bits, step)
    if residue * 2 > step or (residue * 2 == step and mantissa % 2):
        mantissa += 1
    bias = (1 << (exponent_bits - 1)) - 1
    return ((x < 0) << (fraction_bits + exponent_bits)) + ((exponent + bias - 1) << fraction_bits) + mantissa


def precision(t):
    """Ensure integer-to-float conversion preserves all representable bits."""
    for source, calculate in [
        ("A", lambda a, b, k: a),
        ("A + B", lambda a, b, k: a + b),
        ("A - B", lambda a, b, k: a - b),
        ("A * B", lambda a, b, k: a * b),
        ("A shl K", lambda a, b, k: a << k),
        ("A xor B", lambda a, b, k: a ^ b),
        ("not A", lambda a, b, k: ~a),
    ]:
        results = []
        for a, b, k in samples(t):
            x = t.cast(calculate(a, b, k))
            results.append((real_bits(x, 23, 8), real_bits(x, 52, 11)))
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  S: Single;
  D: Double;
  U: Cardinal;
  V: UInt64;
begin
  S := {t.name}({source});
  D := {t.name}({source});
  Move(S, U, SizeOf(S));
  Move(D, V, SizeOf(D));
  Emit(U, V);
end;""", results


def blend(t):
    """Compose two rows of eight samples. Test both fixed-point and floating implementations."""
    expressions = [
        ("X * (256 - Alpha) + Y * Alpha", lambda x, y, w: x * 256 + w * (y - x)),
        ("X * (256 + Alpha) - Y * Alpha", lambda x, y, w: x * 256 + w * (x - y)),
        ("(X - 128) * Alpha + 32768", lambda x, y, w: (x - 128) * w + 32768),
        ("Abs(X - Y) * Alpha", lambda x, y, w: abs(x - y) * w),
        ("X * Y + (X + Y) div 2", lambda x, y, w: x * y + (x + y) // 2),
        ("(X + Y) * 128 + (X - Y) * Alpha", lambda x, y, w: (x + y) * 128 + (x - y) * w),
    ]
    quantizers = [
        ("(Scaled + 128) shr 8", lambda n: (n + 128) // 256),
        ("Scaled div 256", lambda n: n // 256),
        ("Round(Scaled / 256)", lambda n: round(n / 256)),
        ("Trunc(Sqrt(Scaled))", math.isqrt),
    ]
    for formula, calc in expressions:
        for quantizer, quantize in quantizers:
            results = []
            for a, b, k in samples(t):
                pixels = []
                error = 0
                for i in range(8):
                    x, y = (a >> (8 * i)) % 256, (b >> (8 * i)) % 256
                    raw = calc(x, y, (k * 13 + i * 29) % 256)
                    value = min(255, quantize(max(0, raw)))
                    pixels.append(value)
                    error += (value - y) ** 2
                results.append((int.from_bytes(pixels, "little"), error))
            yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  X, Y, Alpha, Scaled, Pixel, I, Error: Integer;
  Output: UInt64;
begin
  Output := 0;
  Error := 0;
  for I := 7 downto 0 do begin
    X := Byte(UInt64(A) shr (I * 8));
    Y := Byte(UInt64(B) shr (I * 8));
    Alpha := Byte(K * 13 + I * 29);
    Scaled := {formula};
    If Scaled < 0 then Scaled := 0;
    Pixel := {quantizer};
    If Pixel > 255 then Pixel := 255;
    Output := (Output shl 8) or UInt64(Pixel);
    Inc(Error, Sqr(Pixel - Y));
  end;
  Emit(Output, Error);
end;""", results

def recurrences(t):
    """Compose four dependent accumulators. Exercise every adjacent pair of operations."""
    u = t.unsigned()
    operations = [
        ("Inc({x}, {y});", lambda x, y, z, k: x + y),
        ("Dec({x}, {y});", lambda x, y, z, k: x - y),
        ("{x} := {x} * {y} + {z};", lambda x, y, z, k: x * y + z),
        ("{x} := {x} xor {y};", lambda x, y, z, k: x ^ y),
        ("{x} := ({x} and not {y}) or ({z} and {y});", lambda x, y, z, k: (x & ~y) | (z & y)),
        ("{x} := ({x} shl K) xor {y};", lambda x, y, z, k: (x << k) ^ y),
        ("{x} := ({u}({x}) shr K) + {y};", lambda x, y, z, k: (u.cast(x) >> k) + y),
        ("{x} := {x} div (({y} and 31) + 1);",
         lambda x, y, z, k: (abs(x) // (1 + y % 32)) * (-1 if x < 0 else 1)),
        ("{x} := {x} mod (({y} and 31) + 1);",
         lambda x, y, z, k: (abs(x) % (1 + y % 32)) * (-1 if x < 0 else 1)),
        ("If {x} < {y} then Inc({x}, {z}) else Dec({x}, {z});",
         lambda x, y, z, k: x + z if x < y else x - z),
        ("If ({x} and {y}) = 0 then {x} := not {x};", lambda x, y, z, k: ~x if x & y == 0 else x),
        ("If Odd({x}) then {x} := {z} - {x};", lambda x, y, z, k: z - x if x % 2 else x),
        ("{x} := {x} + Ord({y} >= {z});", lambda x, y, z, k: x + (y >= z)),
        ("{x} := ({x} + {x}) - ({y} xor {z});", lambda x, y, z, k: 2 * x - (y ^ z)),
        ("{x} := {x} * 5 + {y} * 3 - {z};", lambda x, y, z, k: 5 * x + 3 * y - z),
        ("{x} := {x} + ShortInt({y} - {z});", lambda x, y, z, k: x + I8.cast(y - z)),
    ]
    for seed, pair in enumerate(product(operations, repeat=2)):
        rng = Random(256 * TYPES.index(t) + seed)
        schedule = [*pair, *rng.choices(operations, k=6)]
        instructions = []
        model = []
        for n, (code, run) in enumerate(schedule):
            # The second operation either rewrites the first result or uses it as an operand.
            x = 0 if n == 1 and seed % 2 else n % 4
            y = 0 if n == 1 and x else (x + rng.randrange(1, 4)) % 4
            z = rng.choice([i for i in range(4) if i not in (x, y)])
            instructions.append(code.format(x=f"S.V{x}", y=f"S.V{y}", z=f"S.V{z}", u=u.name))
            model.append((run, x, y, z))
        results = []
        for a, b, k in samples(t):
            cells = [a, b, t.cast(a ^ b), t.cast(a + b + k)]
            for _ in range(3):
                for run, x, y, z in model:
                    cells[x] = t.cast(run(cells[x], cells[y], cells[z], k))
            results.append((t.cast(cells[0] + cells[2]), t.cast(cells[1] ^ cells[3])))
        by_value = seed % 4 in (0, 3)
        declaration = "function Next(S: TState): TState;" if by_value else "procedure Next(var S: TState);"
        if by_value:
            instructions.append("Result := S;")
        call = "S := Next(S);" if by_value else "Next(S);"
        body = "\n    ".join(instructions)
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
type
  TState = record
    V0, V1, V2, V3: {t.name};
  end;
var
  I: Integer;
  S: TState;

  {declaration}
  begin
    {body}
  end;

begin
  S.V0 := A;
  S.V1 := B;
  S.V2 := A xor B;
  S.V3 := A + B + K;
  for I := 1 to 3 do {call}
  Emit({t.name}(S.V0 + S.V2), {t.name}(S.V1 xor S.V3));
end;""", results


def mixed(t):
    """Combine operands of different declared widths before a comparison or a wider assignment."""
    operations = [
        ("L + R", operator.add),
        ("L - R", operator.sub),
        ("L * R", operator.mul),
        ("L and R", operator.and_),
        ("L or R", operator.or_),
        ("L xor R", operator.xor),
        ("L div R", lambda x, y: (abs(x) // abs(y)) * (-1 if (x < 0) != (y < 0) else 1)),
        ("L mod R", lambda x, y: (abs(x) % abs(y)) * (-1 if x < 0 else 1)),
    ]
    for other in TYPES:
        if other == t:
            continue
        if t == U64 or other == U64:
            wide = U64
        elif I64 in (t, other) or (U32 in (t, other) and t.signed != other.signed):
            wide = I64
        elif U32 in (t, other):
            wide = U32
        else:
            wide = I32
        for expression, operation in operations:
            results = []
            for a, b, k in samples(t):
                r = other.cast(b)
                x, y = wide.cast(a), wide.cast(r)
                value = wide.cast(operation(x, y))
                flags = (a < r) + 2 * (a == r) + 4 * (value > a) + 8 * (value >= r)
                results.append((value, flags))
            yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  L: {t.name};
  R: {other.name};
  Value: {wide.name};
  Flags: Integer;
begin
  L := A;
  R := {other.name}(B);
  Value := {expression};
  Flags := Ord(L < R) + 2 * Ord(L = R);
  If Value > L then Inc(Flags, 4);
  If Value >= R then Inc(Flags, 8);
  Emit(Value, Flags);
end;""", results


def scatter(t):
    """Scatter into overlapping lanes. A write can change either of the next operands."""
    operations = [
        ("Inc(X, Y);", lambda x, y, z: x + y),
        ("Dec(X, P^);", lambda x, y, z: x - z),
        ("X := X xor Y;", lambda x, y, z: x ^ y),
        ("X := X * Y + P^;", lambda x, y, z: x * y + z),
        ("If X < Y then X := Y;", lambda x, y, z: max(x, y)),
        ("X := Y - P^;", lambda x, y, z: y - z),
        ("X := (Y and X) or (P^ and not X);", lambda x, y, z: (y & x) | (z & ~x)),
        ("X := X + Byte(Y);", lambda x, y, z: x + y % 256),
    ]
    uses = [
        ("Inc(Y, X);", lambda x, y, z: y + x),
        ("Y := Y xor P^;", lambda x, y, z: y ^ z),
        ("If Odd(X) then Dec(Y);", lambda x, y, z: y - x % 2),
        ("Y := X - Y + P^;", lambda x, y, z: x - y + z),
        ("Y := X + X + Y;", lambda x, y, z: x + x + y),
        ("If P^ > Y then Y := P^;", lambda x, y, z: max(y, z)),
    ]
    for (op, update), (use, consume), inline in product(operations, uses, ("", " inline;")):
        results = []
        for a, b, k in samples(t):
            data = [a, b, t.cast(a + b), t.cast(a - b)]
            score = 0
            for x in range(4):
                y, z = (x + k) % 4, (x + b) % 4
                data[x] = t.cast(update(data[x], data[y], data[z]))
                data[z] = t.cast(data[z] + data[x])
                data[y] = t.cast(consume(data[x], data[y], data[z]))
                score = t.cast(score + (data[y] ^ data[x]))
            results.append((score, t.cast(sum(v * w for v, w in zip(data, (1, 3, 5, 7))))))
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  Data: array[0..3] of {t.name};
  I: Integer;
  Score: {t.name};

  function Adjust(var X, Y: {t.name}; P: P{t.name}Cell): {t.name};{inline}
  begin
    {op}
    Inc(P^, X);
    {use}
    Result := Y xor X;
  end;

begin
  Data[0] := A;
  Data[1] := B;
  Data[2] := A + B;
  Data[3] := A - B;
  Score := 0;
  for I := 0 to 3 do
    Inc(Score, Adjust(Data[I], Data[(I + K) and 3], @Data[(I + B) and 3]));
  Emit(Score, {t.name}(Data[0] + 3 * Data[1] + 5 * Data[2] + 7 * Data[3]));
end;""", results


def paths(t):
    """Cheapest/dearest routes and the number of ties. Enumerate routes independently."""
    def routes(i, j, diagonal):
        if i == j == 0:
            yield (0,)
        for di, dj in ((1, 0), (0, 1), (1, 1)):
            if i < di or j < dj or (di and dj and not diagonal):
                continue
            for prior in routes(i - di, j - dj, diagonal):
                yield prior + (i * 4 + j,)

    weights = [
        ("Cost - Rebate", lambda x, y: x - y),
        ("Abs(Cost - Rebate)", lambda x, y: abs(x - y)),
        ("Cost * Rebate", lambda x, y: x * y),
        ("Sqr(Cost) + Sqr(Rebate)", lambda x, y: x * x + y * y),
    ]
    for diagonal, maximize in product((False, True), repeat=2):
        choices = list(routes(3, 3, diagonal))
        extra = "If (I > 0) and (J > 0) then Visit(Grid[I-1, J-1]);" if diagonal else ""
        op = ">" if maximize else "<"
        for formula, weight in weights:
            results = []
            for a, b, _ in samples(t):
                costs = [weight(a >> n & 15, b >> n & 15) for n in range(0, 64, 4)]
                totals = [sum(costs[index] for index in route) for route in choices]
                best = max(totals) if maximize else min(totals)
                results.append((best, totals.count(best)))
            yield f"""procedure Form(A, B: {t.name}; K: Integer);
type
  TPlan = record
    Total, Ways: Integer;
  end;
var
  Grid: array[0..3, 0..3] of TPlan;
  Best: TPlan;
  I, J, Offset, Cost, Rebate: Integer;

  procedure Visit(const Plan: TPlan);
  begin
    If (Best.Ways = 0) or (Plan.Total {op} Best.Total) then
      Best := Plan
    else If Plan.Total = Best.Total then
      Inc(Best.Ways, Plan.Ways);
  end;

begin
  for I := 0 to 3 do
    for J := 0 to 3 do begin
      Offset := (I * 4 + J) * 4;
      Cost := (UInt64(A) shr Offset) and 15;
      Rebate := (UInt64(B) shr Offset) and 15;
      Best.Total := 0;
      Best.Ways := Ord((I = 0) and (J = 0));
      If I > 0 then Visit(Grid[I-1, J]);
      If J > 0 then Visit(Grid[I, J-1]);
      {extra}
      Inc(Best.Total, {formula});
      Grid[I, J] := Best;
    end;
  Emit(Grid[3, 3].Total, Grid[3, 3].Ways);
end;""", results


def bounds(t):
    """Keep natural bounds visible alongside ordinary, nonredundant ranges."""
    low = -(1 << (t.bits - 1)) if t.signed else 0
    high = low + (1 << t.bits) - 1
    for lower, lo, upper, hi in (
        ("0", 0, f"High({t.name})", high),
        (f"Low({t.name})", low, "7", 7),
        ("1", 1, "31", 31),
        (f"Low({t.name})", low, f"High({t.name})", high),
    ):
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  Outside: Boolean;
  Selected: Integer;
begin
  Outside := (A < {lower}) or (A > {upper});
  If ({upper} >= A) and ({lower} <= A) then Selected := K else Selected := -1;
  Emit(Ord(Outside), Selected);
end;""", [(int(not lo <= a <= hi), k if lo <= a <= hi else -1) for a, _, k in samples(t)]
    if t.bits == 8:
        lo = -10 if t.signed else 1
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
type
  TIndex = {lo}..10;
var
  V: TIndex;
begin
  V := A;
  Emit(Ord((V >= Low(TIndex)) and (V <= High(TIndex))), Ord(V < Low(TIndex)) + 2 * Ord(V > High(TIndex)));
end;""", [(int(lo <= a <= 10), int(a < lo) + 2 * int(a > 10)) for a, _, _ in samples(t)]
    if t == U32:
        yield """procedure Form(A, B: Cardinal; K: Integer);
type
  TIndex = 1..70000;
var
  V: TIndex;
  D: Integer;
begin
  V := A;
  D := -1 - Ord(K < 0);
  Emit(Ord(V >= 0) + 2 * Ord(V <> -1), Ord(V > High(TIndex)) + 2 * Ord((V > D) and (V = D)));
end;""", [(1 if a == 0xFFFFFFFF else 3, int(a > 70000)) for a, _, _ in samples(t)]
    if t == U64:
        yield """procedure Form(A, B: UInt64; K: Integer);
type
  TIndex = 1..7000000000;
  TWide = 0..(UInt128(1) shl 72);
var
  Index: TIndex;
  Zero: Int64;
  V: TWide;
begin
  Index := A;
  Zero := 0;
  V := UInt128(A) shl 64;
  WriteLn(Ord(V < 0), ' ', Ord(V > High(TWide)), ' ', Ord(Index = High(UInt64)), ' ',
          Ord(Index < High(UInt64)), ' ', Ord(Index < 0), ' ', Ord(Index < Zero));
end;""", [(0, int(a > 256), int(a == high), int(a < high), int(a >= 2**63), int(a >= 2**63)) for a, _, _ in samples(t)]
        yield """{$R+}
procedure Form(A, B: UInt64; K: Integer);
type
  TIndex = 0..5000000000;
  TWide = 0..(UInt128(1) shl 72);
var
  Index: TIndex;
  V: TWide;
  D: Integer;
begin
  Index := K;
  V := K;
  D := -K - 1;
  Emit(Ord(V > D) + 2 * Ord(Index > D), Ord(-1 < V) + 2 * Ord(D < Index));
end;
{$R-}""", [(3, 3) for _ in samples(t)]
    if t == I64:
        yield """procedure Form(A, B: Int64; K: Integer);
type
  TWide = -(Int128(1) shl 72)..(Int128(1) shl 72);
var
  V: TWide;
begin
  V := Int128(A) shl 11;
  Emit(Ord((V >= Low(TWide)) and (V <= High(TWide))), Ord(V < Low(TWide)) + 2 * Ord(V > High(TWide)));
end;""", [(int(abs(a) <= 2**61), int(a < -(2**61)) + 2 * int(a > 2**61)) for a, _, _ in samples(t)]
        yield """{$Q+}
procedure Form(A, B: Int64; K: Integer);
var
  AddOK, DivNegative: Integer;
begin
  try
    AddOK := Ord((A + 1 >= 0) and (A + 1 <= High(Int64)));
  except
    on EIntOverflow do AddOK := -1;
  end;
  try
    DivNegative := Ord((A div K > High(Int64)) or (A div K < 0));
  except
    on EDivByZero do DivNegative := -1;
  end;
  Emit(AddOK, DivNegative);
end;
{$Q-}""", [(-1 if a == high else int(a >= -1), -1 if k == 0 else int(a <= -k)) for a, _, k in samples(t)]


def thresholds(t):
    """Finite real comparisons, both as data and as branches in a small classifier."""
    expressions = [
        ("X + Y", lambda x, y: x + y),
        ("X - Y", lambda x, y: x - y),
        ("X * Y", lambda x, y: x * y),
        ("X / Y", lambda x, y: x / y),
        ("X * X + Y * Y", lambda x, y: x * x + y * y),
        ("Sqrt(Sqr(X) + Sqr(Y))", lambda x, y: math.hypot(x, y)),
        ("Abs(X - Y)", lambda x, y: abs(x - y)),
        ("Frac(X)", lambda x, y: x - int(x)),
        ("Int(Y)", lambda x, y: int(y)),
        ("-X", lambda x, y: -x),
        ("X * 0.5 + Y * 0.5", lambda x, y: (x + y) / 2),
        ("Sqr(X - Y)", lambda x, y: (x - y) ** 2),
    ]
    limits = [
        ("0.0", lambda x, y, k: 0),
        ("X", lambda x, y, k: x),
        ("-Y", lambda x, y, k: -y),
        ("K * 0.5", lambda x, y, k: k / 2),
    ]
    comparisons = [("=", operator.eq), ("<>", operator.ne), ("<", operator.lt),
                   ("<=", operator.le), (">", operator.gt), (">=", operator.ge)]
    for i, (expression, calc) in enumerate(expressions):
        for j, (op, compare) in enumerate(comparisons):
            pos = TYPES.index(t)
            limit, threshold = limits[(pos + i + j) % len(limits)]
            real = "Single" if pos < 4 else "Double"
            results = []
            for a, b, k in samples(t):
                x = I8.cast(a) / 8
                y = I8.cast(b) / 4
                decision = compare(calc(x, y), threshold(x, y, k))
                selected = x if decision else y
                results.append((decision, round(selected * 8)))
            yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  X, Y, Value: {real};
  Accepted: Boolean;
begin
  X := ShortInt(A) / 8;
  Y := ShortInt(B) / 4;
  Accepted := ({expression}) {op} {limit};
  If not (({expression}) {op} {limit}) then Value := Y else Value := X;
  Emit(Ord(Accepted), Round(Value * 8));
end;""", results


def number_types(t):
    yield t.name, False
    if t.signed:
        yield {8: "Single", 16: "Double", 32: "Extended", 64: "Currency"}[t.bits], True


def transforms(t):
    """Walsh-Hadamard transform. Compare every output against its signed dot product."""
    for kind, real in number_types(t):
        for n in (8, 16, 32):
            signs = [[-1 if (i & j).bit_count() % 2 else 1 for i in range(n)] for j in range(n)]
            results = []
            for a, b, k in samples(t):
                data = [I16.cast(a + b * i + k * i * i) for i in range(n)]
                output = [sum(v * s for v, s in zip(data, row)) for row in signs]
                results.append(output if real else list(map(t.cast, output)))
            for layout in ("locals", "array", "loop"):
                v = [f"V{i}" if layout == "locals" else f"V[{i}]" for i in range(n)]
                if layout == "locals":
                    decl = f"{', '.join(v)}: {kind};"
                else:
                    decl = f"V: array[0..{n-1}] of {kind};"
                scale = " / 8" if real else ""
                if layout == "loop":
                    decl += "\n  I, J, D: Integer;"
                    body = [f"""for I := 0 to High(V) do V[I] := SmallInt(A + B * I + K * I * I){scale};
  D := 1;
  while D < Length(V) do begin
    I := 0;
    repeat
      for J := I to I + D - 1 do begin
        Temp := V[J];
        V[J] := Temp + V[J+D];
        V[J+D] := Temp - V[J+D];
      end;
      Inc(I, D * 2);
    until I >= Length(V);
    D := D * 2;
  end;"""]
                else:
                    body = [f"{slot} := SmallInt(A + B * {i} + K * {i * i}){scale};" for i, slot in enumerate(v)]
                    for stage in range(n.bit_length() - 1):
                        d = 1 << stage
                        for i in range(n):
                            if i & d:
                                continue
                            left, right = v[i], v[i + d]
                            body += [f"Temp := {left};", f"{left} := Temp + {right};", f"{right} := Temp - {right};"]
                outputs = ", ' ', ".join(f"Trunc({x} * 8)" if real else f"Int64({x})" for x in v)
                statements = "\n  ".join(body)
                source = f"""procedure Form(A, B: {t.name}; K: Integer);
var
  {decl}
  Temp: {kind};
begin
  {statements}
  WriteLn({outputs});
end;"""
                yield source, results
                if layout == "locals" and n == 32 and not real:
                    # Equivalent first samples change live ranges before register allocation.
                    for op in ("xor", "-"):
                        yield source.replace("B * 0 + K * 0", f"(B {op} B) + (K {op} K)"), results


def totals(t):
    """Long sums and sums of squares evaluated by loops, scalar updates and expression trees."""
    def balanced(items):
        if len(items) == 1:
            return items[0]
        mid = len(items) // 2
        return f"({balanced(items[:mid])} + {balanced(items[mid:])})"

    for kind, real in number_types(t):
        for n in (7, 16, 23, 32, 63):
            results = []
            for a, b, k in samples(t):
                xs = [(a + i * b + i * i * k) % 32 for i in range(n)]
                variance = sum((x - y) ** 2 for i, x in enumerate(xs) for y in xs[:i])
                results.append((sum(xs), variance) if real else (t.cast(sum(xs)), t.cast(variance)))
            scale = " / 4" if real else ""
            outputs = "Trunc(Sum * 4), Trunc(Variance * 16)" if real else "Sum, Variance"
            for style in ("loop", "updates", "left", "balanced"):
                if style == "loop":
                    decl = f"X: array[0..{n-1}] of {kind};\n  I: Integer;"
                    code = [f"""for I := Low(X) to High(X) do X[I] := ((A + B * I + K * I * I) and 31){scale};
  Sum := 0;
  Squares := 0;
  for I := Low(X) to High(X) do begin
    Sum := Sum + X[I];
    Squares := Squares + X[I] * X[I];
  end;"""]
                else:
                    xs = [f"X{i}" for i in range(n)]
                    decl = f"{', '.join(xs)}: {kind};"
                    code = [f"{x} := ((A + B * {i} + K * {i * i}) and 31){scale};" for i, x in enumerate(xs)]
                    if style == "updates":
                        code += ["Sum := 0;", "Squares := 0;"]
                        for x in xs:
                            code += [f"Sum := Sum + {x};", f"Squares := Squares + {x} * {x};"]
                    else:
                        add = balanced if style == "balanced" else " + ".join
                        code += [f"Sum := {add(xs)};", f"Squares := {add([f'{x} * {x}' for x in xs])};"]
                body = "\n  ".join(code)
                yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  {decl}
  Sum, Squares, Variance: {kind};
begin
  {body}
  Variance := {n} * Squares - Sum * Sum;
  Emit({outputs});
end;""", results


def snapshots(t):
    """Keep several copies of a reading and revise each independently before settling the total."""
    for real in ("Single", "Double"):
        for n in (3, 6, 9, 10, 11, 12, 15, 16):
            for version in range(4):
                rng = Random(101 * n + version)
                names = [f"V{i}" for i in range(n)]
                rng.shuffle(names)
                count = min(2 + version, n - 1)
                old, new = names[:-count], names[-count:]
                source = old[-1]
                updates = names[:]
                rng.shuffle(updates)
                init = [f"{v} := Base + {i};" for i, v in enumerate(old)]
                clone = [f"{v} := {u};" for v, u in zip(new, [source, *new[:-1]])]
                edit = []
                actions = []
                for v in updates:
                    u = rng.choice(names)
                    op, change = rng.choice([
                        (f"{v} := {v} + {u};", lambda x, y, k: x + y),
                        (f"If K > 1 then {v} := {v} - 1;", lambda x, y, k: x - (k > 1)),
                        (f"If K = 0 then {v} := {u};", lambda x, y, k: y if k == 0 else x),
                        (f"{v} := Adjust({v});", lambda x, y, k: x + 2),
                    ])
                    edit.append(op)
                    actions.append((v, u, change))
                # Leave independent values live across calls, even if the return value is discarded.
                edit.insert(version, "Adjust(K);")
                results = []
                for a, b, k in samples(t):
                    state = {v: I8.cast(a) + i for i, v in enumerate(old)}
                    state[source] = max(state[source], I8.cast(b))
                    for v in new:
                        state[v] = state[source]
                    for v, u, change in actions:
                        state[v] = change(state[v], state[u], k)
                    values = [state[v] for v in names]
                    results.append((sum(values), sum((i + 1) * x for i, x in enumerate(values))))
                first = "\n  ".join(init)
                second = "\n  ".join(clone + edit)
                yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  {', '.join(names)}, Base: {real};

  function Adjust(X: Double): Double;
  begin
    Result := X + 2;
  end;

begin
  Base := ShortInt(A);
  {first}
  If ShortInt(B) > {source} then {source} := ShortInt(B);
  If K > 0 then Adjust(K);
  {second}
  Emit(Trunc({' + '.join(names)}),
       Trunc({' + '.join(f'{i + 1} * {x}' for i, x in enumerate(names))}));
end;""", results


def replays(t):
    # Keep each reproducing type and seed together with its 127 neighbouring bodies.
    seeds = {U32: 7, I32: 10, I64: 14, U16: 15}
    if t in seeds:
        yield from generated(t, TYPES, samples(t), seeds[t])


# Pin the number of distinct procedure bodies before assigning their generated names.
EXTENSIONS = {**COMPOSITIONS, **LIFETIMES, **HORIZONS, **CONSUMERS, **OBSERVATIONS}
FAMILIES = {
    **EXTENSIONS,
    generated: 1024, replays: 512, convert: 4608, recurrences: 2048, steps: 1152, scatter: 768, shifts: 578, thresholds: 576,
    split: 630, snapshots: 512, stream: 448, mixed: 448, paths: 128, bounds: 39,
    meters: 288, packets: 256, pricing: 240, blend: 192, rolling: 128,
    orders: 128, precision: 56, checked: 56, transforms: 124, totals: 240,
}


def generate(family, seed):
    parts = [f"""program Test_{family.__name__};
{{$IFNDEF FPC}}{{$APPTYPE CONSOLE}}{{$ENDIF}}
{{$Q-}}{{$R-}}
uses SysUtils;
type
  TPhase = (Idle, Active, Waiting, Done);
const
  Bits: array[Boolean] of Integer = (0, 1);

procedure Emit(A, B: Int64);
begin
  WriteLn(A, ' ', B);
end;
"""]
    unique = set()
    owners = {}
    calls = []
    expected = []
    for t in TYPES:
        name = t.name
        parts.append(f"""type
  T{name}Row = packed record
    Tag: Byte;
    Value: {name};
  end;
  T{name}Cells = array[0..2] of {name};
  P{name}Cell = ^{name};
  T{name}Op = procedure(A, B: {name}; K: Integer);""")
    for t in TYPES:
        name = t.name
        a, b, k = zip(*samples(t))
        parts.append(f"""procedure Run{name}(Op: T{name}Op);
const
  A: array[0..{len(a)-1}] of UInt64 = ({literals(a)});
  B: array[0..{len(b)-1}] of UInt64 = ({literals(b)});
  K: array[0..{len(k)-1}] of UInt64 = ({literals(k)});
var
  I: Integer;
begin
  for I := Low(A) to High(A) do Op({name}(A[I]), {name}(B[I]), Integer(K[I]));
end;
""")
        if family is generated:
            cases = generated(t, TYPES, samples(t), seed)
        elif family in EXTENSIONS:
            cases = family(t, TYPES, samples(t))
        else:
            cases = family(t)
        for code, results in cases:
            tag = f"{family.__name__}_{name}_{len(calls)+1}"
            if code in unique or len(results) != len(a):
                raise ValueError(f"duplicate or incomplete form {tag}")
            unique.add(code)
            owners[len(parts)] = tag
            parts.append(code.replace("procedure Form(", f"procedure {tag}(").replace("_ID", "_" + tag))
            calls.append((tag, f"  Run{name}({tag});"))
            for inputs, row in zip(samples(t), results):
                values = " ".join(x if isinstance(x, str) else str(I64.cast(x)) for x in row)
                expected.append((tag, inputs, values))
    if len(unique) != FAMILIES[family]:
        raise ValueError(f"{family.__name__}: generated {len(unique)} forms, expected {FAMILIES[family]}")

    def render(omit):
        body = [part if owners.get(i) not in omit else "\n" * part.count("\n") for i, part in enumerate(parts)]
        body += ["begin", *(call for tag, call in calls if tag not in omit), "end.\n"]
        return "\n".join(body)

    def rejected(log, filename):
        # Use only diagnostics on the generated file, never a line in an RTL unit.
        errors = re.findall(r"(?im)^" + re.escape(filename) + r"\((\d+),\d+\) (?:Error|Fatal):",
                            log.read_text(encoding="utf-8", errors="replace"))
        lines = set(map(int, errors))
        start = 1
        for i, part in enumerate(parts):
            tag = owners.get(i)
            end = start + part.count("\n") + 1
            if tag and any(start <= line < end for line in lines):
                yield tag
            start = end

    return render, rejected, expected, len(calls)


def invoke(cmd, log, timeout):
    with log.open("wb") as stdout:
        try:
            return subprocess.run(cmd, cwd=log.parent, stdout=stdout, stderr=subprocess.STDOUT, timeout=timeout).returncode
        except subprocess.TimeoutExpired:
            return "timeout"


def test(args, family, seed=None):
    name = family.__name__ if seed is None else f"generated_{seed}"
    out = args.output.resolve() / name
    out.mkdir()
    render, rejected, expected, count = generate(family, seed)
    path = out / f"{name}.dpr"
    program_text = render(set())
    path.write_text(program_text, encoding="ascii")
    known = {} if args.strict else known_rows(family, program_text, expected)
    (out / "expected.txt").write_text("".join(f"{v}\n" for _, _, v in expected), encoding="ascii")
    failed = False
    for option in dict.fromkeys(args.option or ["O2", "O3"]):
        omitted = set()
        # One compiler error must not hide unrelated wrong results. The original
        # failure stays fatal, even when every remaining procedure passes.
        for attempt in range(16):
            dest = out / option
            if attempt:
                dest /= f"retry-{attempt}"
            dest.mkdir()
            source = path
            if omitted:
                source = dest / path.name
                source.write_text(render(omitted), encoding="ascii")
            program = dest / (name + ".exe" if sys.platform == "win32" else name)
            cmd = [str(args.compiler.resolve()), "-n", f"@{args.config.resolve()}", "-Mdelphi",
                   f"-{option}", f"-FU{dest}", f"-FE{dest}", f"-o{program}", str(source)]
            status = invoke(cmd, dest / "compile.log", 120)
            if not status:
                break
            print(f"{name} {option} compile failed ({status}): {dest / 'compile.log'}")
            failed = True
            if status == "timeout":
                break
            missing = set(rejected(dest / "compile.log", path.name)) - omitted
            if not missing:
                break
            print(f"{name} {option} rejected: {', '.join(sorted(missing))}")
            omitted.update(missing)
            if len(omitted) == count:
                break
        if status:
            continue

        log = dest / "run.log"
        status = invoke([program], log, 30)
        lines = log.read_text(encoding="ascii", errors="backslashreplace").splitlines()
        wanted = [row for row in expected if row[0] not in omitted] if omitted else expected
        accepted, errors = [], []
        for got, row in zip(lines, wanted):
            tag, inputs, want = row
            if got != want:
                report = accepted if got == known.get(row) else errors
                report.append(f"{tag}{inputs}: expected {want}, got {got}")
        if accepted:
            (dest / "known.txt").write_text("\n".join(accepted) + "\n", encoding="ascii")
        if errors:
            (dest / "errors.txt").write_text("\n".join(errors) + "\n", encoding="utf-8")
            print(f"{option} {errors[0]} (details in {dest / 'errors.txt'})")
        print(f"{name} {option} forms={count-len(omitted)} results={len(lines)}/{len(wanted)} "
              f"known={len(accepted)} mismatches={len(errors)} exit={status}")
        if errors or status or len(lines) != len(wanted):
            failed = True
    return failed


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("compiler", type=Path)
    parser.add_argument("config", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--option", choices=["O-", "O1", "O2", "O3"], action="append")
    parser.add_argument("--strict", action="store_true", help="fail on known deviations too")
    select = parser.add_mutually_exclusive_group()
    select.add_argument("--seed", type=int, action="append", help="run only generated procedures for this seed")
    families = {f.__name__: f for f in FAMILIES if f is not generated}
    select.add_argument("--family", choices=families, action="append", help="run only the named computation families")
    args = parser.parse_args()
    args.output.mkdir(parents=True)
    # Each program has a separate working directory. Finish even after another family fails.
    jobs = [] if args.family else [(generated, s) for s in dict.fromkeys(args.seed or (1, 2, 3, 4))]
    if not args.seed:
        jobs.extend((families[name], None) for name in dict.fromkeys(args.family or families))
    with ThreadPoolExecutor(max_workers=4) as pool:
        failures = list(pool.map(lambda job: test(args, *job), jobs))
    print(f"Mega computations: {len(jobs)} programs, {sum(FAMILIES[f] for f, _ in jobs)} forms, "
          f"{sum(failures)} failed programs")
    return any(failures)


if __name__ == "__main__":
    sys.exit(main())
