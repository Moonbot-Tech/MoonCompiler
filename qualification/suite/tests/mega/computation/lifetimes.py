"""Keep multiple generations of a value live across operations and branches."""

import operator
from itertools import product


def boundaries(t, types, vectors):
    """Vary both the overwrite point and scan order of a circular history."""
    for capacity, backward, hi_first, start in product((2, 3, 5, 8), (False, True), (False, True), (0, 1)):
        scan = f"Count - 1 downto {start}" if backward else f"{start} to Count - 1"
        checks = ["If Data[J] < Lo then Lo := Data[J];", "If Data[J] > Hi then Hi := Data[J];"]
        if hi_first:
            checks.reverse()
        rows = []
        for a, b, k in vectors:
            xs = [types[2].cast(a + i*b + k*i*i) for i in range(15)]
            xs = [x for x in xs if x]
            windows = [xs[max(0, end-capacity):end] for end in range(1, len(xs)+1)]
            rows.append((sum(map(min, windows)), sum(map(max, windows))))
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
const
  Capacity = {capacity};
var
  Data: array[0..Capacity] of Integer;
  I, J, Count, Head, X, Lo, Hi: Integer;
  LowSum, HighSum: Int64;

  procedure Put(var Cell: Integer; Value: Integer);
  begin
    Cell := Value;
  end;

begin
  FillChar(Data, SizeOf(Data), 0);
  Data[Capacity] := 1234567;
  Count := 0;
  Head := 0;
  LowSum := 0;
  HighSum := 0;
  for I := 0 to 14 do begin
    X := SmallInt(A + B * I + K * I * I);
    If X = 0 then Continue;
    Put(Data[Head], X);
    Head := (Head + 1) mod Capacity;
    If Count < Capacity then Inc(Count);
    Lo := Data[0];
    Hi := Lo;
    for J := {scan} do begin
      {checks[0]}
      {checks[1]}
    end;
    Inc(LowSum, Lo);
    Inc(HighSum, Hi);
  end;
  Emit(LowSum, HighSum);
end;""", rows


def decisions(t, types, vectors):
    """Equal expressions in the second operand of a loop exit or a conditional update."""
    expressions = ["Byte(Ord(P))", "SmallInt(X)", "Word(Trunc(D * 8))", "Byte(X xor X)",
                   "Integer(K and 1)", "Length(S)", "Ord(Odd(X))", "Ord(X > B)"]
    for value, rel, op, action in product(expressions, ("=", "<>"), ("and", "or"), ("Break", "Continue", "mark")):
        decision = rel == "="
        body = "Inc(Hits, I)" if action == "mark" else action
        rows = []
        for a, b, k in vectors:
            x = a
            hits = 0
            for i in range(1, 6):
                if ((i > 1 and decision) if op == "and" else (i > 1 or decision)):
                    if action == "Break":
                        break
                    if action == "Continue":
                        continue
                    hits += i
                x = t.cast(3*x + b + i)
            rows.append((x, hits))
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  X: {t.name};
  P: TPhase;
  S: ShortString;
  D: Double;
  Hits, I: Integer;
begin
  X := A;
  Hits := 0;
  P := TPhase(K and 3);
  D := ShortInt(B) / 8;
  S := 'test';
  for I := 1 to 5 do begin
    If (I > 1) {op} ({value} {rel} {value}) then {body};
    X := 3 * X + B + I;
    P := TPhase(Byte(X) and 3);
    D := ShortInt(X) / 8;
    S[0] := AnsiChar(Byte(X) and 3);
  end;
  Emit(X, Hits);
end;""", rows


def widen(t, types, vectors):
    """Change a packed field after consuming it with a differently typed neighbour."""
    for other, shift, op, swap in product(types, (0, 3, 11), ("and", "or", "xor"), (False, True)):
        apply = {"and": operator.and_, "or": operator.or_, "xor": operator.xor}[op]
        lhs, rhs = "Int64(Cell.X)", "Int64(Cell.Y)"
        if swap:
            lhs, rhs = rhs, lhs
        rows = []
        for a, b, k in vectors:
            y = other.cast(b)
            old = types[-2].cast(apply(a, y))
            new = t.cast(a + k)
            rows.append((old, types[-2].cast((old << shift) + new - y)))
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  Cell: packed record
    X: {t.name};
    Y: {other.name};
    Padding: UInt64;
  end;
  Old, Fresh: Int64;

  procedure ReadPair(var X: {t.name});
  begin
    Old := {lhs} {op} {rhs};
    Inc(X, K);
    Fresh := (Old shl {shift}) + Int64(X) - Int64(Cell.Y);
  end;

begin
  Cell.X := A;
  Cell.Y := {other.name}(B);
  Cell.Padding := not UInt64(K);
  ReadPair(Cell.X);
  Emit(Old, Fresh);
end;""", rows


def residues(t, types, vectors):
    """A quotient and a remainder share one input across calls and typed loads."""
    for d, item, order in product((3, 5, 7, 10, 13, 26, 31, 127), types[:4], (0, 1)):
        rows = []
        for a, b, k in vectors:
            x = item.cast(a)
            digits = []
            for i in range(1, 6):
                q, r = divmod(abs(x), d)
                digits.append(chr(65 + r % 26))
                x = item.cast((q if x >= 0 else -q) + b + i*k)
            rows.append(("X" + "".join(digits), x))
        append = f"Text := Copy(Text + AnsiChar(65 + Abs(Value mod {d}) mod 26), 1, 16);"
        divide = f"Q := Value div {d};"
        first, second = (divide, append) if order else (append, divide)
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  S: AnsiString;
  X: {item.name};

  procedure Update(var Value: {item.name}; var Text: AnsiString);
  var
    I, Q: Integer;
  begin
    for I := 1 to 5 do begin
      {first}
      {second}
      Value := {item.name}(Q + B + I * K);
    end;
  end;

begin
  X := {item.name}(A);
  S := 'X';
  Update(X, S);
  WriteLn(S, ' ', Int64(X));
end;""", rows


def forks(t, types, vectors):
    """Read the old and new versions of a real value on either side of arithmetic."""
    for real, op, change, test in product(("Single", "Double"), ("+", "-", "*"), ("X", "Y"), range(4)):
        apply = {"+": operator.add, "-": operator.sub, "*": operator.mul}[op]
        update = f"{change} := {change} + 3;"
        capture = "Z := X;"
        actions = [update, capture] if test % 2 else [capture, update]
        actions.insert(1 if test < 2 else 0, f"Saved := Saved {op} Y;")
        code = "\n  ".join(actions)
        rows = []
        for a, b, k in vectors:
            x, y = types[0].cast(a), types[0].cast(b)
            z = x + (3 if change == "X" and test % 2 else 0)
            result = apply(x, y + (3 if change == "Y" and test == 1 else 0))
            rows.append((result, z, y + (3 if change == "Y" else 0)))
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  X, Y, Saved, Z: {real};
begin
  X := ShortInt(A);
  Y := ShortInt(B);
  Saved := X;
  {code}
  X := Saved;
  WriteLn(Trunc(X), ' ', Trunc(Z), ' ', Trunc(Y));
end;""", rows


def stores(t, types, vectors):
    """Shifts change only the field. The same count also contributes to an independent result."""
    for width, op, offset, update in product(types, ("shl", "shr"), (0, 1, 3), ("", "Inc(X);\n    ")):
        rows = []
        for a, b, k in vectors:
            x = width.cast(a + bool(update))
            shift = k % width.bits
            value = width.cast(x << shift) if op == "shl" else width.cast(width.unsigned().cast(x) >> shift)
            rows.append((value, types[-2].cast(b + k + 170 + 85)))
        src = "X" if op == "shl" else f"{width.unsigned().name}(X)"
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  State: packed record
    Before: array[0..{offset}] of Byte;
    Value: {width.name};
    After: Byte;
  end;

  procedure Shift(var X: {width.name}; Count: Integer);
  begin
    {update}X := {src} {op} Count;
  end;

begin
  State.Before[{offset}] := 170;
  State.Value := {width.name}(A);
  State.After := 85;
  Shift(State.Value, K and {width.bits-1});
  Emit(State.Value, Int64(B) + K + State.Before[{offset}] + State.After);
end;""", rows


def shifted(t, types, vectors):
    """Widen before shifting, then truncate only at assignment. Cross bit 31 on 64-bit operands."""
    for wide in types[4:]:
        if wide.bits < t.bits:
            continue
        for op in ("shl", "shr"):
            for count in (None, 1, wide.bits // 2, wide.bits - 1):
                rhs = "N" if count is None else str(count)
                rows = []
                for a, b, k in vectors:
                    old = wide.unsigned().cast(a)
                    values = []
                    for n in (k, wide.bits - 1 - k, (k + 3) % wide.bits):
                        shift = n if count is None else count
                        values.append(t.cast(old << shift if op == "shl" else old >> shift))
                    rows.append(values)
                yield f"""procedure Scale_ID(var X: {t.name}; N: Integer);
begin
  X := {wide.name}(X) {op} {rhs};
end;

procedure Form(A, B: {t.name}; K: Integer);
var
  X, Y, Z: {t.name};
begin
  X := A;
  Y := A;
  Z := A;
  Scale_ID(X, K);
  Scale_ID(Y, {wide.bits - 1} - K);
  Scale_ID(Z, (K + 3) and {wide.bits-1});
  WriteLn(Int64(X), ' ', Int64(Y), ' ', Int64(Z));
end;""", rows


def complements(t, types, vectors):
    """A folded identity must retain its run-time width when consumed by NOT."""
    for narrow in types[:6]:
        for diff in ("A xor A", "A - A", "Ord(B <> B)", "Ord(K > K)"):
            value = narrow.cast(-1)
            rows = [(value, narrow.cast(a ^ value), narrow.cast(value + b)) for a, b, k in vectors]
            yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  X: {narrow.name};
  Y: Int64;
begin
  X := {narrow.name}(A);
  Y := Int64(not {narrow.name}({diff}));
  WriteLn(Y, ' ', Int64({narrow.name}(X xor Y)), ' ', Int64({narrow.name}(Y + B)));
end;""", rows


def counts(t, types, vectors):
    """The mask, and not the final storage width, decides whether a count can reach 32."""
    for mask, op, constant_first in product((7, 15, 31, 32, 47, 63), ("shl", "shr"), (False, True)):
        expr = f"{mask} and N" if constant_first else f"N and {mask}"
        rows = []
        for a, b, k in vectors:
            x = types[-1].cast(a)
            shifts = [n & mask for n in (k, k + 32, b)]
            rows.append([t.cast(x << n if op == "shl" else x >> n) for n in shifts])
        yield f"""procedure MoveBits_ID(var V: {t.name}; N: Integer);
begin
  V := UInt64(V) {op} ({expr});
end;

procedure Form(A, B: {t.name}; K: Integer);
var
  X, Y, Z: {t.name};
begin
  X := A;
  Y := A;
  Z := A;
  MoveBits_ID(X, K);
  MoveBits_ID(Y, K + 32);
  MoveBits_ID(Z, Integer(B));
  WriteLn(Int64(X), ' ', Int64(Y), ' ', Int64(Z));
end;""", rows


def moduli(t, types, vectors):
    """Mixed signed divisors with identical values must compute the same unsigned remainder."""
    if t != types[-1]:
        return
    for bits, delta, checks in product((31, 32, 33, 40, 62), (-1, 0, 1), ("+", "-")):
        d = (1 << bits) + delta
        rows = []
        for a, _, _ in vectors:
            q, r = divmod(a, d)
            rows.append((q, r, r, r, 1))
        yield f"""{{$Q{checks}}}{{$R{checks}}}
procedure Form(A, B: UInt64; K: Integer);
var
  Calls: Integer;
  D, R: Int64;

  function ReadValue: UInt64;
  begin
    Inc(Calls);
    Result := A;
  end;

begin
  Calls := 0;
  D := {d};
  R := ReadValue mod Int64({d});
  WriteLn(A div Int64({d}), ' ', R, ' ', A mod D, ' ', A mod UInt64({d}), ' ', Calls);
end;
{{$Q-}}{{$R-}}""", rows
    for d, checks in product((-2, -1, 1), ("+", "-")):
        rows = []
        for a, _, _ in vectors:
            q, r = divmod(a, t.cast(d))
            rows.append((types[-2].cast(q), types[-2].cast(r)) * 2)
        yield f"""{{$Q{checks}}}{{$R{checks}}}
procedure Form(A, B: UInt64; K: Integer);
var
  D: Int64;
begin
  D := {d};
  WriteLn(A div Int64({d}), ' ', A mod Int64({d}), ' ', A div D, ' ', A mod D);
end;
{{$Q-}}{{$R-}}""", rows
    for expr, divisor in (("A mod Int64(-2)", -2), ("A mod D", -2), ("A div Int64(1)", 1), ("A div D", 1)):
        rows = []
        for a, _, _ in vectors:
            v = a if divisor == 1 else a % t.cast(divisor)
            signed = types[-2].cast(v)
            half = abs(signed) // 2
            rows.append((signed, 0, v // 2, v % 3, int(signed < 0), -half if signed < 0 else half, v // 2))
        yield f"""procedure Form(A, B: UInt64; K: Integer);
var
  D: Int64;
begin
  D := {divisor};
  WriteLn({expr}, ' ', Ord(({expr}) < 0), ' ', ({expr}) div 2, ' ', ({expr}) mod 3,
    ' ', Ord(Int64({expr}) < 0), ' ', Int64({expr}) div 2, ' ', (({expr}) * 1) div 2);
end;""", rows


def signflags(t, types, vectors):
    """A narrow operation can have the right bits and still give the next branch the wrong sign."""
    for x, y in ((types[1], types[2]), (types[2], types[1]), (types[0], types[1]), (types[3], types[3])):
        for mask in (None, 511, 32767, -128, -255, -256, -32768, -65535, -65536):
            other = "Y" if mask is None else f"({mask})"
            decl = f"\n  Y: {y.name};" if mask is None else ""
            init = f"\n  Y := {y.name}(B);" if mask is None else ""
            for op, calc in (("and", operator.and_), ("or", operator.or_), ("xor", operator.xor)):
                rows = []
                for a, b, k in vectors:
                    value = calc(x.cast(a), y.cast(b) if mask is None else mask)
                    rows.append((1 if value < 0 else 2 if value == 0 else 4, value))
                yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  X: {x.name};{decl}
  Flags: Integer;
begin
  X := {x.name}(A);{init}
  Flags := Ord((X {op} {other}) < 0);
  If ({other} {op} X) = 0 then Inc(Flags, 2);
  If (X {op} {other}) > 0 then Inc(Flags, 4);
  Emit(Flags, X {op} {other});
end;""", rows
    if t.name in ("Byte", "Word"):
        high = 1 << t.bits
        for op in ("+", "or", "xor"):
            for shift in (1, t.bits - 1, t.bits, t.bits + 1):
                yield f"""function Restore_ID(var V: {t.name}): Integer;
begin
  Result := {t.name}((V {op} {high}) shr {shift});
end;

procedure Form(A, B: {t.name}; K: Integer);
begin
  Emit(Restore_ID(A), Ord(SarLongInt(Integer(A), 1) < {high // 4 - 1}));
end;""", [(t.cast((a + high) >> shift), int((a >> 1) < high // 4 - 1)) for a, _, _ in vectors]
    if t.name == "Byte":
        rows = []
        for a, _, _ in vectors:
            values = [(((x >> 1) + 1) & 127) + 129 for x in (a, 252)]
            rows.append(tuple(int((x >> 1) < 63) for x in values for _ in range(2)))
        yield """procedure Test_ID(var V: Byte);
begin
  Write(Ord((((((Integer(V) shr 1) + 1) and 127) + 129) shr 1) < 63), ' ',
    Ord(SarLongInt((((Integer(V) shr 1) + 1) and 127) + 129, 1) < 63));
end;

procedure Form(A, B: Byte; K: Integer);
begin
  Test_ID(A);
  Write(' ');
  B := 252;
  Test_ID(B);
  WriteLn;
end;""", rows


def typednot(t, types, vectors):
    """Type and value of NOT after arithmetic, comparisons and nested casts fold to constants."""
    for expr in ("A and 0", "0 and A"):
        for mask in (0, 255):
            kind = types[2] if mask and t == types[0] else t
            operand = f"({expr}) or $FF" if mask else expr
            yield f"""procedure Form(A, B: {t.name}; K: Integer);
begin
  Emit(Int64(not ({operand})), SizeOf(not ({operand})));
end;""", [(kind.cast(~mask), kind.bits // 8) for _ in vectors]
    if t.bits >= 32:
        for expr in ("A * 0", "A mod 1"):
            yield f"""procedure Form(A, B: {t.name}; K: Integer);
begin
  Emit(Int64(not ({expr})), SizeOf(not ({expr})));
end;""", [(t.cast(-1), t.bits // 8) for _ in vectors]
    for item in types[:6]:
        for expr, result in (("X xor X", 0), ("Ord(X = X)", 1), ("(X xor X) + 3", 3),
                             ("not Byte(X xor X)", 255), ("Succ(X - X)", 1), ("Abs(X - X)", 0),
                             ("Round((X xor X) / 2)", 0), ("Trunc((X - X) * 0.1)", 0),
                             ("Ord(Byte(X) > 255)", 0)):
            value = f"not {item.name}({expr})"
            rows = [(item.cast(~result), item.bits // 8) for _ in vectors]
            yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  X: {t.name};
begin
  X := A;
  Emit(Int64({value}), SizeOf({value}));
end;""", rows
    if t.name != "Integer":
        return
    # An outer cast would hide a wrong choice of type inside the expression.
    for expr in ("(A xor A) + 255", "(A - A) or 255", "((A xor A) + 511) mod 256",
                 "((A xor A) + 511) div 2", "-((A - A) - 255)", "Succ((A xor A) + 254)"):
        yield f"""procedure Form(A, B: Integer; K: Integer);
var
  M: Integer;
begin
  M := not ({expr});
  WriteLn(M, ' ', SizeOf(not ({expr})), ' ', M and B);
end;""", [(-256, 4, b & -256) for _, b, _ in vectors]
    for checks, expr in product(("-", "+"), ("A xor A", "A and 0", "A * 0", "A mod 1")):
        yield f"""{{$Q{checks}}}{{$R{checks}}}
procedure Form(A, B: Integer; K: Integer);
var
  M: Cardinal;
begin
  try
    M := (not Cardinal({expr})) + 1;
    WriteLn(M);
  except
    on EIntOverflow do WriteLn(-1);
  end;
end;
{{$Q-}}{{$R-}}""", [(-1 if checks == "+" else 0,) for _ in vectors]
    for target in ("Integer", "Int64"):
        yield f"""{{$Q+}}{{$R+}}
procedure Form(A, B: Integer; K: Integer);
begin
  try
    WriteLn(-({target}(A xor A) + Low({target})));
  except
    on EIntOverflow do WriteLn(1);
  end;
end;
{{$Q-}}{{$R-}}""", [(1,) for _ in vectors]


def fullcounts(t, types, vectors):
    """Both halves of a full-width shift count must reach the same compiled callee."""
    if t.bits == 64:
        return
    for op in ("shl", "shr"):
        rows = []
        for a, b, k in vectors:
            v = types[-1].cast(a)
            rows.append([t.cast(v << i if op == "shl" else v >> i) for i in range(64)])
        yield f"""procedure Shift_ID(var V: {t.name}; Count: Integer);
begin
  V := UInt64(V) {op} Count;
end;

procedure Form(A, B: {t.name}; K: Integer);
var
  V: {t.name};
  I: Integer;
begin
  for I := 0 to 63 do begin
    V := A;
    Shift_ID(V, I);
    If I > 0 then Write(' ');
    Write(Int64(V));
  end;
  WriteLn;
end;""", rows


LIFETIMES = {
    signflags: 889, typednot: 488, fullcounts: 12,
    shifted: 224, counts: 192, complements: 192, boundaries: 256, decisions: 768, widen: 1152,
    residues: 512, forks: 384, stores: 768, moduli: 40,
}
