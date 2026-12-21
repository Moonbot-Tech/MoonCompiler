"""Pascal computations with independent references for control flow, storage and arithmetic."""

import math
import operator
import struct
from itertools import product


def zones(t, types, vectors):
    """A switch straddles zero, the sign bit, a narrowing boundary, or the limits of the selector."""
    half = 1 << (t.bits - 1)
    starts = [-half, half - 24, -12] if t.signed else [0, 2 * half - 24, half - 12]
    if t.bits >= 16:
        starts.extend((116, 244))
    if t.bits >= 32:
        starts.extend((32756, 65524))
    if t.bits == 64:
        starts.extend((2**31 - 12, 2**32 - 12, -(2**32) - 12 if t.signed else 2**63 + 2**32 - 12))
    patterns = [
        "123456789abcdef123456789", "111112202033044456007788",
        "010000200300000000456700", "1470ab03ce00f62d50809700",
    ]

    def literal(x):
        return f"{t.name}(${x % 2**t.bits:X})"

    for start, pattern, direct in product(starts, patterns, (False, True)):
        # A label can designate several singletons or whole intervals in one arm.
        arms = []
        for code in sorted(set(pattern) - {"0"}):
            ranges = []
            for i, digit in enumerate(pattern):
                if digit != code or i and pattern[i - 1] == digit:
                    continue
                end = i
                while end + 1 < len(pattern) and pattern[end + 1] == digit:
                    end += 1
                label = literal(start + i)
                if end != i:
                    label += ".." + literal(start + end)
                ranges.append(label)
            arms.append(f"{', '.join(ranges)}: D := {int(code, 16)};")
        labels = "\n      ".join(arms)
        value = f"{t.name}({literal(start)} + J)"
        assign = "" if direct else f"X := {value};\n    "
        selector = value if direct else "X"
        results = []
        for a, b, k in vectors:
            order = [(a % 256 + b % 256 + k + 5 * i) % 24 for i in range(24)]
            digits = "".join(pattern[i] for i in order)
            results.append((int(digits[:12], 16), int(digits[12:], 16)))
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  I, J, D: Integer;
  X: {t.name};
  Trace: array[0..1] of Int64;
begin
  Trace[0] := 0;
  Trace[1] := 0;
  for I := 0 to 23 do begin
    J := (Integer(Byte(A)) + Byte(B) + K + 5 * I) mod 24;
    {assign}case {selector} of
      {labels}
    else
      D := 0;
    end;
    Trace[I div 12] := Trace[I div 12] * 16 + D;
  end;
  Emit(Trace[0], Trace[1]);
end;""", results


def endpoints(t, types, vectors):
    """Change the loop bound and its backing cell after entry. Even a broken loop must terminate."""
    lo = -(1 << (t.bits - 1)) if t.signed else 0
    hi = lo + (1 << t.bits) - 1
    for reverse, edge, bound, skip in product((False, True), ("Low", "High"), ("Limit", "StopAt", "Bounds[1]"), (0, 1)):
        base = lo if edge == "Low" else hi - 7
        init = f"Low({t.name})" if edge == "Low" else f"High({t.name}) - 7"
        first, last = ("R", "L") if reverse else ("L", "R")
        direction = "downto" if reverse else "to"
        change = f"Limit := {first};\n    Bounds[1] := {first};"
        action = "If Odd(I) then Continue;" if skip else "If I = B then Break;"
        results = []
        for a, b, k in vectors:
            x, y = base + a % 8, base + 7 - k % 8
            values = list(range(x, y + 1))
            if reverse:
                values.reverse()
            count = trace = 0
            for i in values:
                count += 1
                if skip and i % 2:
                    continue
                if not skip and i == b:
                    break
                trace = trace * 256 + i % 256
            results.append((count + 16 * (bound == "StopAt"), trace))
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  Base, L, R, I, Limit: {t.name};
  Bounds: array[1..2] of {t.name};
  Calls, Count: Integer;
  Trace: UInt64;

  function StopAt: {t.name};
  begin
    Inc(Calls);
    Result := Limit;
  end;

begin
  Base := {init};
  L := Base + (A and 7);
  R := Base + (7 - (K and 7));
  Limit := {last};
  Bounds[1] := Limit;
  Count := 0;
  Calls := 0;
  Trace := 0;
  for I := {first} {direction} {bound} do begin
    Inc(Count);
    If Count > 8 then Break;
    {change}
    {action}
    Trace := (Trace shl 8) or Byte(I);
  end;
  Emit(Count + 16 * Calls, Int64(Trace));
end;""", results


def subviews(t, types, vectors):
    """Rebase subarrays to zero. Reading by value must survive writes through an overlapping view."""
    for n, distance, order, mode in product((3, 7, 12, 17), (-1, 0, 1), (False, True), ("", "const ", "var ")):
        first, second = max(0, -distance), max(0, distance)
        end = n + abs(distance)
        direction = "High(X) downto 0" if order else "0 to High(X)"
        results = []
        for a, b, k in vectors:
            cells = [t.cast(a + b * i + k * i**2) for i in range(end)]
            source = cells if mode else cells.copy()
            for i in reversed(range(n)) if order else range(n):
                y = i + second
                cells[y] = t.cast(3 * cells[y] - source[first + i])
                cells[y] = t.cast(cells[y] ^ source[first + (i + k) % n])
            results.append(cells)
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  Data: array[-3..{end - 4}] of {t.name};
  I: Integer;

  procedure Apply({mode}X: array of {t.name}; var Y: array of {t.name});
  var
    J: Integer;
  begin
    for J := {direction} do begin
      Y[J] := 3 * Y[J] - X[J];
      Y[J] := Y[J] xor X[(J + K) mod Length(X)];
    end;
  end;

begin
  for I := 0 to {end - 1} do Data[I - 3] := A + I * B + K * I * I;
  Apply(Data[{first - 3}..{first + n - 4}], Data[{second - 3}..{second + n - 4}]);
  Write(Int64(Data[-3]));
  for I := -2 to High(Data) do Write(' ', Int64(Data[I]));
  WriteLn;
end;""", results


def relays(t, types, vectors):
    """Reorder live arguments in tail calls. Capture the current frame before and after recursion."""
    permutations = [(1, 2, 3, 0), (3, 2, 0, 1), (2, 3, 0, 1), (3, 1, 1, 0), (0, 2, 1, 3)]
    for perm, depth, tail, call in product(permutations, (1, 2, 7), (False, True), ("Step", "Bridge")):
        next_args = [f"X{i}" for i in perm]
        next_args[2] = f"{t.name}({next_args[2]} + X0 + N)"
        next_args[3] = f"{t.name}({next_args[3]} xor X1)"
        args = ", ".join(next_args)
        done = "Exit({});" if tail else "Result := {};\n    Restore;"
        restore = "" if tail else """
    procedure Restore;
    begin
      Inc(Result, X0 - X2 + N);
      Seen := Seen * 5 + X1 - X3;
    end;
"""
        bridge = "" if call == "Step" else f"""
    function Bridge(Y0, Y1, Y2, Y3: {t.name}; Level: Integer): {t.name};
    begin
      Result := Step(Y0, Y1, Y2, Y3, Level);
    end;
"""
        invoke = done.format(f"{call}({args}, N - 1)")
        results = []
        for a, b, k in vectors:
            x = [a, b, t.cast(a - b), t.cast(b + k)]
            frames = []
            seen = 0
            for n in range(depth + k % 4, 0, -1):
                frames.append((x, n))
                seen = t.cast(seen * 3 + x[0] + x[3])
                y = [x[i] for i in perm]
                y[2] = t.cast(y[2] + x[0] + n)
                y[3] = t.cast(y[3] ^ x[1])
                x = y
            total = sum(v * w for v, w in zip(x, (1, 3, 5, 7)))
            if not tail:
                for x, n in reversed(frames):
                    total += x[0] - x[2] + n
                    seen = t.cast(seen * 5 + x[1] - x[3])
            results.append((t.cast(total), seen))
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  Seen, Value: {t.name};

  function Step(X0, X1, X2, X3: {t.name}; N: Integer): {t.name};
{bridge}{restore}
  begin
    If N = 0 then Exit(X0 + X1 * 3 + X2 * 5 + X3 * 7);
    Seen := Seen * 3 + X0 + X3;
    {invoke}
  end;

begin
  Seen := 0;
  Value := Step(A, B, A - B, B + K, {depth} + (K and 3));
  Emit(Value, Seen);
end;""", results


def fixedpoint(t, types, vectors):
    """Keep a ten-thousandth visible in a large account. All monetary results are exact."""
    formulas = [
        ("(X + Y) - X", lambda x, y, n: y),
        ("X - (X - Y)", lambda x, y, n: y),
        ("(X + N) - X", lambda x, y, n: n * 10000),
        ("(X - N) + Y", lambda x, y, n: x - n * 10000 + y),
        ("Abs(X + Y) - Abs(X)", lambda x, y, n: abs(x + y) - abs(x)),
        ("N * X - Y", lambda x, y, n: n * x - y),
        ("X * N + Y", lambda x, y, n: n * x + y),
        ("(X * 2) / 2", lambda x, y, n: x),
        ("(X / 5) * 5", lambda x, y, n: x),
        ("X * Rate", lambda x, y, n: x * 3 // 5),
        ("X / Rate", lambda x, y, n: x * 5 // 3),
    ]
    for power, (expr, evaluate), packed in product((0, 20, 36, 49, 55), formulas, (False, True)):
        results = []
        for a, b, k in vectors:
            # Divide and multiply by 0.6000 without a decimal rounding step.
            x = ((1 << power) + a % 256 - 128) * 15 * (-1 if k % 2 else 1)
            y = types[2].cast(b) * 10000 + (2 * k + 1)
            z = evaluate(x, y, a % 8 - 4)
            results.append((z, z < x, z == x, z > y))
        decl = "X, Y, Z: Currency;"
        if packed:
            decl = "Row: packed record\n    Pad: Byte;\n    X, Y, Z: Currency;\n  end;"
        code = f"""Move(Raw, X, 8);
  Raw := Int64(SmallInt(B)) * 10000 + 2 * K + 1;
  Move(Raw, Y, 8);
  Z := {expr};
  Move(Z, Raw, 8);
  WriteLn(Raw, ' ', Ord(Z < X), ' ', Ord(Z = X), ' ', Ord(Z > Y));"""
        if packed:
            for name in "XYZ":
                code = code.replace(name, "Row." + name)
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  {decl}
  Rate: Currency;
  Raw: Int64;
  N: Integer;
begin
  N := Integer(A and 7) - 4;
  Rate := 0.6;
  Raw := (Int64({1 << power}) + Integer(Byte(A)) - 128) * 15;
  If Odd(K) then Raw := -Raw;
  {code}
end;""", results


def polarities(t, types, vectors):
    """Signed zero, denormals, the boundaries of the normal interval and both infinities."""
    formats = [("Single", "Cardinal", "<f", 23, 8), ("Double", "UInt64", "<d", 52, 11)]
    comparisons = [("=", operator.eq), ("<>", operator.ne), ("<", operator.lt),
                   ("<=", operator.le), (">", operator.gt), (">=", operator.ge)]
    for (real, integer, fmt, bits, exponent), (rel, compare) in product(formats, comparisons):
        inf = (2**exponent - 1) << bits
        sign = 2 ** (bits + exponent)
        magnitudes = (0, 1, 2**bits - 1, 2**bits, inf // 2, inf - 1, inf, 0)
        table = ", ".join(f"{integer}(${x:X})" for x in magnitudes)

        def real_value(raw):
            return struct.unpack(fmt, raw.to_bytes(struct.calcsize(fmt), "little"))[0]

        for expr, transform in (("X", lambda x: x), ("-X", lambda x: x ^ sign),
                                ("Abs(X)", lambda x: x & ~sign), ("-Abs(X)", lambda x: x | sign)):
            results = []
            for a, b, k in vectors:
                row = []
                flags = 0
                for i in range(8):
                    x = magnitudes[i] + (sign if (a + i) % 2 else 0)
                    y = magnitudes[(i + k) % 8] + (sign if (b + i) % 2 else 0)
                    z = transform(x)
                    row.append(z)
                    lhs, rhs = real_value(z), real_value(y)
                    flags = 8 * flags + compare(lhs, rhs) + 2 * compare(rhs, lhs) + 4 * compare(lhs, 0)
                results.append((*row, flags))
            yield f"""procedure Form(A, B: {t.name}; K: Integer);
const
  Values: array[0..7] of {integer} = ({table});
  Sign = {integer}(${sign:X});
var
  X, Y, Z: {real};
  U, V: {integer};
  I, Flags: Integer;
begin
  Flags := 0;
  for I := 0 to 7 do begin
    U := Values[I];
    V := Values[(I + K) and 7];
    If Odd(A + I) then U := U or Sign;
    If Odd(B + I) then V := V or Sign;
    Move(U, X, SizeOf(X));
    Move(V, Y, SizeOf(Y));
    Z := {expr};
    Move(Z, U, SizeOf(Z));
    Flags := 8 * Flags + Ord(Z {rel} Y);
    If Y {rel} Z then Inc(Flags, 2);
    If {expr} {rel} 0 then Inc(Flags, 4);
    Write(Int64(U), ' ');
  end;
  WriteLn(Flags);
end;""", results


def masks(t, types, vectors):
    """Consume a widened ordinal with an immediate wider than its original storage."""
    operations = [("and", operator.and_), ("or", operator.or_), ("xor", operator.xor)]
    constants = [2**n - 1 for n in (7, 8, 9, 10, 15, 16, 17, 24, 31, 32, 33, 40, 63)]
    constants += [128, 256, 32768, 65536, 0xFF00, 0xA55A, -128, -256, -32768, -65536, -2**32]
    for mask, (op, apply), packed in product(constants, operations, (False, True)):
        slot = "Row.Value" if packed else "X"
        expr = f"{slot} {op} ({mask})"
        decl = f"Row: T{t.name}Row;" if packed else f"X: {t.name};"
        results = []
        for a, b, k in vectors:
            value = apply(a, mask)
            shifted = apply(t.cast(a + k), mask)
            results.append(((value - 511) * 15, shifted + b))
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  {decl}
  L, R: Int64;
begin
  {slot} := A;
  L := (Int64(1) + Int64({expr}) - 512) * 15;
  Inc({slot}, K);
  R := Int64({expr}) + Int64(B);
  Emit(L, R);
end;""", results


def bindings(t, types, vectors):
    """Keep two different instances and overrides bound through a pair of method variables."""
    for op, direct, stride in product(("+", "-", "xor"), (False, True), (0, 1, 3)):
        combine = {"+": operator.add, "-": operator.sub, "xor": operator.xor}[op]
        if direct:
            decl = setup = ""
            statement = f"Obj[W].Items[J] := Obj[V].Items[H] {op} Delta;"
        else:
            decl = f"""
  ReadAt: array[0..1] of function(Index: Integer): {t.name} of object;
  Store: array[0..1] of procedure(Index: Integer; Value: {t.name}) of object;"""
            setup = """
      ReadAt[I] := Obj[I].Fetch;
      Store[I] := Obj[I].Put;"""
            statement = f"Store[W](J, ReadAt[V](H) {op} Delta);"
        results = []
        for a, b, k in vectors:
            cells = [[t.cast(a + b * i + bank) for i in range(4)] for bank in range(2)]
            reads = [0, 0]
            writes = [0, 0]
            for i in range(10):
                v, w = i % 2, (i + k) % 2
                h, j = (a + i) % 4, (b + stride * i) % 4
                reads[v] += 1
                value = t.cast(cells[v][h] + v * reads[v])
                delta = t.cast(b + i * k)
                writes[w] += 1
                cells[w][j] = t.cast(combine(value, delta) - w * writes[w])
            results.append((*cells[0], *cells[1], *reads, *writes))
        yield f"""type
  TBank_ID = class
    Data: array[0..3] of {t.name};
    Reads, Writes: Integer;
    function Fetch(Index: Integer): {t.name}; virtual;
    procedure Put(Index: Integer; Value: {t.name}); virtual;
    property Items[Index: Integer]: {t.name} read Fetch write Put;
  end;
  TOffset_ID = class(TBank_ID)
    function Fetch(Index: Integer): {t.name}; override;
    procedure Put(Index: Integer; Value: {t.name}); override;
  end;

function TBank_ID.Fetch(Index: Integer): {t.name};
begin
  Inc(Reads);
  Result := Data[Index];
end;

procedure TBank_ID.Put(Index: Integer; Value: {t.name});
begin
  Inc(Writes);
  Data[Index] := Value;
end;

function TOffset_ID.Fetch(Index: Integer): {t.name};
begin
  Result := inherited Fetch(Index);
  Inc(Result, Reads);
end;

procedure TOffset_ID.Put(Index: Integer; Value: {t.name});
begin
  inherited Put(Index, Value - Writes - 1);
end;

procedure Form(A, B: {t.name}; K: Integer);
var
  Obj: array[0..1] of TBank_ID;{decl}
  I, J, V, W, H: Integer;
  Delta: {t.name};
begin
  Obj[0] := TBank_ID.Create;
  Obj[1] := TOffset_ID.Create;
  try
    for I := 0 to 1 do begin{setup}
      for J := 0 to 3 do Obj[I].Data[J] := A + B * J + I;
    end;
    for I := 0 to 9 do begin
      V := I and 1;
      W := (I + K) and 1;
      H := (A + I) and 3;
      J := (B + {stride} * I) and 3;
      Delta := B + I * K;
      {statement}
    end;
    for I := 0 to 1 do
      for J := 0 to 3 do Write(Int64(Obj[I].Data[J]), ' ');
    WriteLn(Obj[0].Reads, ' ', Obj[1].Reads, ' ', Obj[0].Writes, ' ', Obj[1].Writes);
  finally
    Obj[1].Free;
    Obj[0].Free;
  end;
end;""", results


def editions(t, types, vectors):
    """Resize or copy shared arrays of managed records. Examine all surviving generations."""
    for n, string, change, saved in product((2, 5, 9), ("AnsiString", "UnicodeString"), (-2, 0, 3), (0, 1)):
        length = n + change
        detach = "R := Copy(R, 0, Length(R));" if saved else "SetLength(R, Length(R));"
        results = []
        for a, b, k in vectors:
            original = [(t.cast(a + i * b), "AB") for i in range(n)]
            j = k % n
            original[j] = t.cast(original[j][0] + b), "AZ"
            middle = original.copy()
            for i, (x, text) in enumerate(original):
                middle[i] = t.cast(x ^ b), chr(67 + (x + k) % 256 % 13) + text[1]
            final = (middle + [(0, "")] * max(0, change))[:length]
            for i in reversed(range(length)):
                x, text = final[i]
                y = final[(i + 1) % length][0]
                final[i] = t.cast(3 * x - y + i), text + chr(80 + y % 8)
            results.append([length] + [item for edition in (original, middle, final) for pair in edition for item in pair])
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
type
  TEntry = record
    X: {t.name};
    Text: {string};
  end;
  TEntries = array of TEntry;
var
  First, Second, R: TEntries;
  I, J: Integer;
  Y: {t.name};

  procedure Show(const Entries: TEntries);
  var
    E: TEntry;
  begin
    for E in Entries do Write(' ', Int64(E.X), ' ', E.Text);
  end;

begin
  SetLength(R, {n});
  for I := 0 to High(R) do begin
    R[I].X := A + I * B;
    R[I].Text := 'AB';
  end;
  First := R;
  J := K mod Length(R);
  Inc(R[J].X, B);
  R[J].Text[2] := 'Z';
  {detach}
  for I := 0 to High(R) do begin
    R[I].Text[1] := AnsiChar(67 + (Byte(R[I].X + K) mod 13));
    R[I].X := R[I].X xor B;
  end;
  Second := R;
  SetLength(R, {length});
  for I := High(R) downto 0 do begin
    Y := R[(I + 1) mod Length(R)].X;
    R[I].X := 3 * R[I].X - Y + I;
    R[I].Text := R[I].Text + AnsiChar(80 + (Y and 7));
  end;
  Write(Length(R));
  Show(First);
  Show(Second);
  Show(R);
  WriteLn;
end;""", results


def varargs(t, types, vectors):
    """A list of heterogeneous expressions owns more than one temporary of the same type."""
    formats = [
        ("Integer(SmallInt({x}))", types[2].cast),
        ("Int64({x})", types[-2].cast),
        ("Odd({x})", lambda v: v % 2),
        ("Currency(ShortInt({x}) / 8)", types[0].cast),
        ("Extended(SmallInt({x})) / 4", types[2].cast),
        ("AnsiChar(Byte({x}))", types[1].cast),
    ]
    for n, first, forward in product((3, 6, 9, 17, 25), range(len(formats)), (False, True)):
        items = [formats[(first + i) % len(formats)] for i in range(n)]
        values = [expr.format(x=f"Int64(A) + {i + 1} * Int64(B) + {i * i} * K") for i, (expr, _) in enumerate(items)]
        arguments = ",\n    ".join(values)
        results = []
        for a, b, k in vectors:
            results.append([convert(a + (i + 1) * b + i**2 * k) for i, (_, convert) in enumerate(items)])
        extra = """
  procedure ForwardList(const Values: array of const);
  begin
    PrintValues(Values);
  end;
""" if forward else ""
        call = "ForwardList" if forward else "PrintValues"
        yield f"""procedure Form(A, B: {t.name}; K: Integer);

  procedure PrintValues(const Values: array of const);
  var
    I: Integer;
    X: Int64;
  begin
    for I := 0 to High(Values) do begin
      case Values[I].VType of
        vtInteger: X := Values[I].VInteger;
        vtInt64: X := Values[I].VInt64^;
        vtBoolean: X := Ord(Values[I].VBoolean);
        vtCurrency: X := Trunc(Values[I].VCurrency^ * 8);
        vtExtended: X := Trunc(Values[I].VExtended^ * 4);
        vtChar: X := Ord(Values[I].VChar);
      else
        X := -7777777;
      end;
      If I > 0 then Write(' ');
      Write(X);
    end;
    WriteLn;
  end;
{extra}
begin
  {call}([
    {arguments}]);
end;""", results


def radicals(t, types, vectors):
    """Round a square root by comparing the radicand with the square of the half-ulp midpoint."""
    formats = [("Single", 23, "Cardinal", "<f"), ("Double", 52, "UInt64", "<d")]
    for (real, bits, integer, fmt), delta, invert in product(formats, (-2, -1, 0, 1, 2), (False, True)):
        for power in (3, bits // 4, (bits - 1) // 2):
            base = 2**power
            results = []
            for a, b, k in vectors:
                n = base + (a + b + k) % base
                x = n * n + delta
                shift = bits - (x.bit_length() - 1) // 2
                scaled = x << (2 * shift)
                lower = math.isqrt(scaled)
                rounded = lower + (4 * scaled > (2 * lower + 1)**2)
                root = rounded / (1 << shift)
                if invert:
                    root = -root
                raw = int.from_bytes(struct.pack(fmt, root), "little")
                results.append((raw, int(root), round(root), abs(root) > n, abs(root) == n))
            yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  N: Int64;
  X, Root: {real};
  Raw: {integer};
begin
  N := {base} + ((A + B + K) and {base - 1});
  X := N * N + ({delta});
  Root := {'-' if invert else ''}Sqrt(X);
  Move(Root, Raw, SizeOf(Root));
  WriteLn(Int64(Raw), ' ', Trunc(Root), ' ', Round(Root), ' ', Ord(Abs(Root) > N), ' ', Ord(Abs(Root) = N));
end;""", results


def visits(t, types, vectors):
    """The value cancels. Observable calls must still run, in either operand order."""
    forms = [
        ("Get(A) - Get(A)", 2, lambda a, b: 0),
        ("Get(A) xor Get(A)", 2, lambda a, b: 0),
        ("Get(A) and Get(A)", 2, lambda a, b: a),
        ("Get(A) or Get(A)", 2, lambda a, b: a),
        ("Get(A) * 0", 1, lambda a, b: 0),
        ("0 * Get(A)", 1, lambda a, b: 0),
        ("Get(A) and 0", 1, lambda a, b: 0),
        ("Get(A) or (-1)", 1, lambda a, b: -1),
        ("0 shl (Get(A) and 7)", 1, lambda a, b: 0),
        ("Get(A) mod 1", 1, lambda a, b: 0),
        ("Ord(Get(A) = Get(A))", 2, lambda a, b: 1),
        ("Ord(Get(A) < Get(A))", 2, lambda a, b: 0),
        ("(Get(A) + Get(B)) - Get(A)", 3, lambda a, b: b),
        ("Get(A) * Get(B) - Get(B) * Get(A)", 4, lambda a, b: 0),
        ("Ord((Get(A) > Get(B)) xor (Get(B) < Get(A)))", 4, lambda a, b: 0),
    ]
    for (expr, times, value), inline, nested in product(forms, ("", " inline;"), (False, True)):
        header = f"procedure Form(A, B: {t.name}; K: Integer);"
        function = f"""function Get_ID(X: {t.name}): {t.name};{inline}
begin
  Inc(Calls_ID);
  Result := X;
end;"""
        results = [(t.cast(value(a, b)), k + times) for a, b, k in vectors]
        yield f"""{header if nested else ''}
var
  Calls_ID: Integer;
{function}
{'' if nested else header}
var
  Y: {t.name};
begin
  Calls_ID := K;
  Y := {expr.replace('Get(', 'Get_ID(')};
  Emit(Y, Calls_ID);
end;""", results


def divisors(t, types, vectors):
    """Quotient and remainder with constants beyond the range of a small dividend."""
    divisors = [127, 128, 129, 255, 256, 257, 32767, 32768, 32769, 65535, 65536, 65537,
                2**31 - 1, 2**31, 2**31 + 1, 2**32 - 1, 2**32, 2**32 + 1, 2**63 - 1]
    if t.signed:
        divisors += [-n for n in divisors]
    if t == types[-1]:
        divisors += [2**33, 2**40, 2**62]
    for d, reverse in product(divisors, (False, True)):
        first, second = f"Q := A div ({d});", f"R := A mod ({d});"
        if reverse:
            first, second = second, first
        results = []
        for a, _, _ in vectors:
            q = abs(a) // abs(d)
            if (a < 0) != (d < 0):
                q = -q
            results.append((q, a - q * d))
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  Q, R: Int64;
begin
  {first}
  {second}
  Emit(Q, R);
end;""", results


def stencils(t, types, vectors):
    """Double-buffered periodic grids. Expand the kernel into a single convolution in Python."""
    shapes = [(3, 5), (4, 4), (5, 7), (7, 2)]
    taps = [(0, 0, 1), (1, 0, 2), (-1, 0, -1), (0, 1, -1), (-1, -1, 3)]
    for (h, w), steps, real in product(shapes, (1, 2, 3, 5), (False, True)):
        weights = {(0, 0): 1}
        for _ in range(steps):
            expanded = {}
            for (i, j), weight in weights.items():
                for di, dj, coeff in taps:
                    cell = ((i + di) % h, (j + dj) % w)
                    expanded[cell] = expanded.get(cell, 0) + coeff * weight
            weights = expanded
        results = []
        for a, b, k in vectors:
            data = [[types[0].cast(a + b * i + j * k + i * j * 7) for j in range(w)] for i in range(h)]
            row = []
            for i in range(h):
                for j in range(w):
                    value = sum(coeff * data[(i + di) % h][(j + dj) % w] for (di, dj), coeff in weights.items())
                    row.append(value if real else t.cast(value))
            results.append(row)
        kind = "Double" if real else t.name
        scale = " / 8" if real else ""
        observe = "Trunc(Grid[P, I, J] * 8)" if real else "Int64(Grid[P, I, J])"
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
const
  H = {h};
  W = {w};
var
  Grid: array[0..1, -2..H-3, 2..W+1] of {kind};
  I, J, P, N, U, D, L, R: Integer;
begin
  P := 0;
  for I := 0 to H - 1 do
    for J := 0 to W - 1 do
      Grid[P, I - 2, J + 2] := ShortInt(A + B * I + J * K + I * J * 7){scale};
  for N := 1 to {steps} do begin
    for I := -2 to H - 3 do begin
      U := I - 1;
      D := I + 1;
      If U < -2 then U := H - 3;
      If D > H - 3 then D := -2;
      for J := 2 to W + 1 do begin
        L := J - 1;
        R := J + 1;
        If L < 2 then L := W + 1;
        If R > W + 1 then R := 2;
        Grid[1 - P, I, J] := Grid[P, I, J] + 2 * Grid[P, D, J] - Grid[P, U, J]
                           - Grid[P, I, R] + 3 * Grid[P, U, L];
      end;
    end;
    P := 1 - P;
  end;
  for I := -2 to H - 3 do
    for J := 2 to W + 1 do begin
      If (I <> -2) or (J <> 2) then Write(' ');
      Write({observe});
    end;
  WriteLn;
end;""", results


HORIZONS = {
    zones: 400, endpoints: 192, subviews: 576, relays: 480, fixedpoint: 880,
    polarities: 384, masks: 1152, bindings: 144, editions: 288, varargs: 480,
    radicals: 480, visits: 480, divisors: 462, stencils: 256,
}
