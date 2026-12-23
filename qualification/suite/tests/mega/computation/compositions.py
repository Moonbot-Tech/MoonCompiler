"""Short computations in which storage, evaluation order and calls affect the answer."""

import operator
import struct
from fractions import Fraction
from itertools import permutations, product
from math import prod


def overlaps(t, types, vectors):
    """Change two partially overlapping integers, observing all sixteen bytes after each step."""
    operations = [
        ("Inc(X, Y)", lambda x, y, k: x + y),
        ("Dec(X, Y)", lambda x, y, k: x - y),
        ("X := Y - X * 3", lambda x, y, k: y - 3 * x),
        ("X := X xor (UInt64(Y) shl (K and 7))", lambda x, y, k: x ^ (y << (k % 8))),
        ("X := (X and not UInt64(Y)) or (Y and K)", lambda x, y, k: (x & ~y) | (y & k)),
        (f"If X < {t.name}(Y) then X := Y else Inc(X)", lambda x, y, k: max(x + 1, t.cast(y))),
    ]
    for other, (statement, change) in product(types, operations):
        results = []
        for a, b, k in vectors:
            data = bytearray((a % 2**64).to_bytes(8, "little") + (b % 2**64).to_bytes(8, "little"))

            def read(at, kind):
                return int.from_bytes(data[at:at + kind.bits // 8], "little", signed=kind.signed)

            def write(at, kind, value):
                data[at:at + kind.bits // 8] = kind.cast(value).to_bytes(kind.bits // 8, "little", signed=kind.signed)

            row = []
            for n in range(4):
                # The second write starts at offsets 0, +1, -1, +3 modulo nine.
                i, j = (k + 3 * n) % 9, (k + 3 * n * n + n) % 9
                old = read(i, t)
                write(i, t, change(old, read(j, other), k))
                write(j, other, read(j, other) + (read(i, t) ^ old) + k)
                if read(i, t) == old:
                    write(i, t, old - 1)
                row.extend(int.from_bytes(data[start:start + 8], "little") for start in (0, 8))
            results.append(row)

        x, y = t.name, other.name
        for access in ("var", "pointer", "move"):
            locals_text = ""
            params = f"var X: {x}; var Y: {y}"
            pointers = f"P{x}Cell(@Data[I])^, P{y}Cell(@Data[J])^"
            update = f"Old := X;\n    {statement};"
            merge = f"Y := Y + {y}(X xor Old) + K;"
            check = "If X = Old then Dec(X);"
            body = "\n    ".join((update, merge, check))
            if access == "pointer":
                params = f"X: P{x}Cell; Y: P{y}Cell"
                pointers = "@Data[I], @Data[J]"
                body = body.replace("X", "X^").replace("Y", "Y^")
            if access == "move":
                params = "var L, R: Byte"
                pointers = "Data[I], Data[J]"
                locals_text = f"""
    X: {x};
    Y: {y};"""
                body = f"""Move(L, X, SizeOf(X));
    Move(R, Y, SizeOf(Y));
    {update}
    Move(X, L, SizeOf(X));
    Move(R, Y, SizeOf(Y));
    {merge}
    Move(Y, R, SizeOf(Y));
    Move(L, X, SizeOf(X));
    {check}
    Move(X, L, SizeOf(X));"""
            yield f"""procedure Form(A, B: {x}; K: Integer);
var
  Data: array[0..15] of Byte;
  N, I, J: Integer;
  Lo, Hi: UInt64;

  procedure Update({params});
  var
    Old: {x};{locals_text}
  begin
    {body}
  end;

begin
  Lo := UInt64(A);
  Hi := UInt64(B);
  Move(Lo, Data[0], 8);
  Move(Hi, Data[8], 8);
  for N := 0 to 3 do begin
    I := (K + 3 * N) mod 9;
    J := (K + 3 * N * N + N) mod 9;
    Update({pointers});
    Move(Data[0], Lo, 8);
    Move(Data[8], Hi, 8);
    If N > 0 then Write(' ');
    Write(Int64(Lo), ' ', Int64(Hi));
  end;
  WriteLn;
end;""", results


def membership(t, types, vectors):
    """Update sets across byte and word boundaries. Inspect every member as well as the decisions."""
    formulas = [
        ("(L + R) - [X]", lambda l, r, x, y: (l | r) - {x}),
        ("(L - R) + [Y]", lambda l, r, x, y: (l - r) | {y}),
        ("(L + R) - (L * R)", lambda l, r, x, y: l ^ r),
        ("L * (R + [Y])", lambda l, r, x, y: l & (r | {y})),
        ("[Low(TIndex)..High(TIndex)] - (L + R)", lambda l, r, x, y: universe - (l | r)),
        ("(R - L) + [X, Y]", lambda l, r, x, y: (r - l) | {x, y}),
        ("(L + [X]) * (R + [X])", lambda l, r, x, y: (l & r) | {x}),
        ("(L - [Y]) + (R - [X])", lambda l, r, x, y: (l - {y}) | (r - {x})),
    ]
    domains = [(0, 8), (0, 16), (0, 32), (0, 64), (0, 128), (0, 256), (27, 32), (119, 64)]
    for (lo, width), (formula, compute) in product(domains, formulas):
        hi = lo + width - 1
        universe = set(range(lo, hi + 1))
        results = []
        for a, b, k in vectors:
            left, right = {lo, hi}, set(range(lo, lo + k % width + 1))
            decisions = 0
            for i in range(10):
                x = lo + (a + i * 31) % width
                y = lo + (b + k * i) % width
                left.add(x)
                if x in right:
                    right.discard(y)
                else:
                    right.add(y)
                left = compute(left, right, x, y)
                flags = (x in left) + 2 * (y in left) + 4 * (left <= right) + 8 * (left == right)
                decisions = 16 * decisions + flags
            bits = sum(1 << (i - lo) for i in left)
            results.append((decisions, *(bits >> i & (2**64 - 1) for i in range(0, width, 64))))
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
type
  TIndex = {lo}..{hi};
  TSlots = set of TIndex;
var
  L, R: TSlots;
  X, Y: TIndex;
  I, J: Integer;
  History: Int64;
  Words: array[0..{(width - 1) // 64}] of UInt64;
begin
  History := 0;
  L := [Low(TIndex), High(TIndex)];
  R := [Low(TIndex)..TIndex({lo} + (K and {width - 1}))];
  for I := 0 to 9 do begin
    X := {lo} + ((A + I * 31) and {width - 1});
    Y := {lo} + ((B + K * I) and {width - 1});
    Include(L, X);
    If X in R then Exclude(R, Y) else Include(R, Y);
    L := {formula};
    History := History shl 4;
    If X in L then Inc(History);
    If Y in L then Inc(History, 2);
    If L <= R then Inc(History, 4);
    If L = R then Inc(History, 8);
  end;
  FillChar(Words, SizeOf(Words), 0);
  for X in L do begin
    J := X - Low(TIndex);
    Words[J shr 6] := Words[J shr 6] or (UInt64(1) shl (J and 63));
  end;
  Write(History);
  for I := Low(Words) to High(Words) do Write(' ', Int64(Words[I]));
  WriteLn;
end;""", results


def shiftedsets(t, types, vectors):
    """Sets with compact storage and a nonzero lower bound."""
    start = (1, 8, 16, 27, 63, 121, 179, 239)[types.index(t)]
    results = []
    for a, b, k in vectors:
        x, y = a % 16, (b + k) % 16
        slots = {0, 15, x} - {y}
        results.append((sum(1 << i for i in slots), x in slots))
    yield f"""procedure Form(A, B: {t.name}; K: Integer);
type
  TIndex = {start}..{start + 15};
  TSlots = set of TIndex;
var
  L: TSlots;
  X, Y, I: TIndex;
  Mask: Integer;
begin
  X := {start} + (A and 15);
  Y := {start} + ((B + K) and 15);
  L := [Low(TIndex), High(TIndex)];
  Include(L, X);
  Exclude(L, Y);
  Mask := 0;
  for I in L do Mask := Mask or (1 shl (I - Low(TIndex)));
  Emit(Mask, Ord(X in L));
end;""", results


def guards(t, types, vectors):
    """All binary trees over four predicates, with short or complete evaluation and nonlocal exits."""
    shapes = [
        (((0, 1), 2), 3), ((0, (1, 2)), 3), ((0, 1), (2, 3)),
        (0, ((1, 2), 3)), (0, (1, (2, 3))),
    ]
    predicates = ["Odd(X)", "X < B", "(X and B) = 0", "ShortInt(X) >= ShortInt(B)"]
    for shape, operators, full in product(shapes, range(8), (False, True)):
        # An operator belongs to the gap immediately to the left of its right subtree.
        def tree(node):
            if isinstance(node, int):
                weight = 4 ** node
                return f"Visit({weight}, {predicates[node]})", lambda flags: (flags[node], weight), node
            lhs, left, first_leaf = tree(node[0])
            rhs, right, middle = tree(node[1])
            is_or = bool(operators & (1 << (middle - 1)))

            def evaluate(flags):
                a, first = left(flags)
                if not full and a == is_or:
                    return a, first
                b, second = right(flags)
                return (a or b if is_or else a and b), first + second

            return f"({lhs} {'or' if is_or else 'and'} {rhs})", evaluate, first_leaf

        expression, evaluate, _ = tree(shape)
        results = []
        for a, b, k in vectors:
            x, history = a, 0
            for i in range(6):
                flags = [x % 2 == 1, x < b, (x & b) == 0, types[0].cast(x) >= types[0].cast(b)]
                accepted, visits = evaluate(flags)
                action = (k + i) % 8 if accepted else -1
                if action not in (0, 1, 2, 3):
                    x = t.cast(x + b)
                # finally records the path even on Continue, Break, Exit and Abort.
                history = history * 1024 + visits + 256 * accepted
                x = t.cast(x + visits + i)
                if action in (1, 2):
                    break
                if action == 3:
                    history += 512
                    x = t.cast(x ^ b)
            results.append((x, history))
        yield f"""{{$B{'+' if full else '-'}}}
procedure Form(A, B: {t.name}; K: Integer);
var
  X: {t.name};
  History: Int64;
  Seen: Integer;

  function Visit(Weight: Integer; Value: Boolean): Boolean;
  begin
    Inc(Seen, Weight);
    Result := Value;
  end;

  procedure Run;
  var
    I: Integer;
    Accept: Boolean;
  begin
    for I := 0 to 5 do begin
      Seen := 0;
      Accept := {expression};
      try
        try
          If Accept then
            case (K + I) and 7 of
              0: Continue;
              1: Break;
              2: Exit;
              3: Abort;
            end;
          Inc(X, B);
        finally
          History := (History shl 10) + Seen + 256 * Ord(Accept);
          Inc(X, Seen + I);
        end;
      except
        on EAbort do begin
          Inc(History, 512);
          X := X xor B;
        end;
      end;
    end;
  end;

begin
  X := A;
  History := 0;
  Run;
  Emit(X, History);
end;
{{$B-}}""", results


def handoffs(t, types, vectors):
    """Fold mixed scalar arguments into a record, then use that same record as the next input."""
    kinds = ("Single", "SmallInt", "Double", "Byte", "Currency", "Int64", "Word", "ShortInt")
    fields = [
        ("Code", t.name, "A", "Int64(P.Code)", "P.Code + Moment"),
        ("Level", "Single", "ShortInt(B) / 8", "Trunc(P.Level * 8)", "P.Level + ({total}) / 8"),
        ("Peak", "Byte", "Byte(K)", "P.Peak", "Byte(P.Peak + Byte(P.Code) + Abs(Moment))"),
        ("Power", "Double", "K / 16", "Trunc(P.Power * 16)", "P.Power + ({squares}) / 16"),
    ]
    for count, size, style in product((3, 4, 5, 8, 13, 19), range(1, 5), range(4)):
        layout = "packed " if style % 2 else ""
        args = [kinds[i % len(kinds)] for i in range(count)]
        params, inputs, values = [], [], []
        for i, kind in enumerate(args):
            params.append(f"X{i}: {kind}")
            shift = 0 if kind in ("Byte", "Word") else 16
            bits = f"((P.Code + {i + 1} * B + I * {i + 3}) and 31)"
            # DCC64 keeps a masked UInt64 unsigned. Center the five-bit
            # sample in a signed type before passing it as a real argument.
            if t.name == "UInt64" and shift:
                bits = f"Integer({bits})"
            arg = f"{bits} - {shift}"
            real = kind in ("Single", "Double", "Currency")
            inputs.append(f"({arg}) / 8" if real else arg)
            values.append(f"Trunc(X{i} * 8)" if real else f"X{i}")
        middle = count // 2
        params.insert(middle, "P: TReading_ID")
        inputs.insert(middle, "P")
        signature = "; ".join(params)
        argument_list = ", ".join(inputs)
        decl = "\n    ".join(f"{name}: {kind};" for name, kind, *_ in fields[:size])
        initial = "\n  ".join(f"P.{name} := {start};" for name, _, start, *_ in fields[:size])
        assign = "\n  ".join(f"Result.{name} := {expr};" for name, *_, expr in fields[:size])
        output = ", ' ', ".join(expr for _, _, _, expr, _ in fields[:size])
        moment = " + ".join(f"{i + 1} * {x}" for i, x in enumerate(values))
        assign = assign.format(total=" + ".join(values), squares=" + ".join(f"Sqr({x})" for x in values))
        callee, setup, callback = "Fold_ID", "", ""
        if style >= 2:
            callee = "Call"
            callback = f"\n  Call: function({signature}): TReading_ID;"
            setup = "\n  Call := Fold_ID;"
        results = []
        for a, b, k in vectors:
            code, level, peak, power = a, types[0].cast(b), k, k
            row = []
            for step in range(3):
                xs = [(code + (i + 1) * b + step * (i + 3)) % 32 - (0 if kind in ("Byte", "Word") else 16)
                      for i, kind in enumerate(args)]
                weighted = sum((i + 1) * x for i, x in enumerate(xs))
                peak = (peak + code + abs(weighted)) % 256
                code = t.cast(code + weighted)
                level += sum(xs)
                power += sum(x * x for x in xs)
                row.extend([code, level, peak, power][:size])
            results.append(row)
        yield f"""type
  TReading_ID = {layout}record
    {decl}
  end;

function Fold_ID({signature}): TReading_ID;
var
  Moment: Int64;
begin
  Moment := {moment};
  {assign}
end;

procedure Form(A, B: {t.name}; K: Integer);
var
  P: TReading_ID;
  I: Integer;{callback}
begin
  {initial}{setup}
  for I := 0 to 2 do begin
    P := {callee}({argument_list});
    If I > 0 then Write(' ');
    Write({output});
  end;
  WriteLn;
end;""", results


def limbs(t, types, vectors):
    """Accumulate a full product using carries or borrows in binary and decimal radices."""
    radices = [(256, 8, "Byte"), (10000, 5, "Word"), (65536, 4, "Word"),
               (10**9, 3, "Cardinal"), (2**32, 2, "Cardinal")]
    for (base, n, digit), subtract, reverse, runtime in product(radices, (False, True), (False, True), (False, True)):
        declaration = "" if runtime else f"const\n    Base = UInt64({base});\n  "
        params = "Base: UInt64" if runtime else ""
        argument = f"UInt64({base})" if runtime else ""
        order = "High(U) downto 0" if reverse else "0 to High(U)"
        # Subtract by adding to the digitwise complement, then complement back.
        addend = "Base - 1 - W[I + J]" if subtract else "W[I + J]"
        residue = "Base - 1 - (D mod Base)" if subtract else "D mod Base"
        results = []
        for a, b, k in vectors:
            x, y = a % 2**64, ~b % 2**64
            z = ((a ^ b) << k) % 2**64
            value = z - x * y if subtract else z + x * y
            row = []
            for _ in range(2 * n):
                value, part = divmod(value, base)
                row.append(part)
            results.append(row)
        yield f"""procedure Form(A, B: {t.name}; K: Integer);

  procedure Accumulate({params});
  {declaration}var
    U, V: array[0..{n - 1}] of {digit};
    W: array[0..{2 * n - 1}] of {digit};
    I, J: Integer;
    X, Y, Z, Carry, D: UInt64;
  begin
    X := UInt64(A);
    Y := not UInt64(B);
    Z := (UInt64(A) xor UInt64(B)) shl K;
    FillChar(W, SizeOf(W), 0);
    for I := 0 to High(U) do begin
      U[I] := X mod Base;
      X := X div Base;
      V[I] := Y mod Base;
      Y := Y div Base;
      W[I] := Z mod Base;
      Z := Z div Base;
    end;
    for I := {order} do begin
      Carry := 0;
      for J := 0 to High(W) - I do begin
        D := Carry;
        If J <= High(V) then Inc(D, UInt64(U[I]) * V[J])
        else If Carry = 0 then Break;
        Inc(D, {addend});
        W[I + J] := {residue};
        Carry := D div Base;
      end;
    end;
    Write(W[0]);
    for I := 1 to High(W) do Write(' ', W[I]);
    WriteLn;
  end;

begin
  Accumulate({argument});
end;""", results


def rounding(t, types, vectors):
    """Compare both stored bit patterns around a power of two, including ties and cancellation."""
    formats = [("Single", 23, "Cardinal", "<f"), ("Double", 52, "UInt64", "<d")]
    operations = [("+", operator.add), ("-", operator.sub), ("*", operator.mul), ("/", operator.truediv)]
    for real, precision, integer, fmt in formats:
        bias = 1 << precision

        def store(value):
            # All nonzero intermediates are normal. Scale to one ulp and round the exact fraction.
            if value:
                magnitude = abs(value)
                exponent = magnitude.numerator.bit_length() - magnitude.denominator.bit_length()
                if magnitude < Fraction(2) ** exponent:
                    exponent -= 1
                step = Fraction(2) ** (exponent - precision)
                value = round(value / step) * step
            return value, int.from_bytes(struct.pack(fmt, float(value)), "little")

        offsets = [
            ("OddPart / 2", lambda n: Fraction(n, 2)),
            ("OddPart / 4", lambda n: Fraction(n, 4)),
            ("OddPart / 8", lambda n: Fraction(n, 8)),
            (f"1.0 + OddPart / {bias}", lambda n: 1 + Fraction(n, bias)),
        ]
        for (source, offset), (op, compute) in product(offsets, operations):
            first = []
            for a, b, k in vectors:
                x = Fraction(bias + a % 32 - 16)
                y = offset(2 * (b % 32) + 1)
                if k & 1:
                    x = -x
                if k & 2:
                    y = -y
                z, bits = store(compute(x, y))
                first.append((x, y, z, bits))
            for (op2, follow), operand in zip(operations, ("X", "X", "Y", "Y")):
                results = []
                for x, y, z, bits in first:
                    w, after = store(follow(z, x if operand == "X" else y))
                    results.append((bits, after, round(z), int(z), round(w), int(w), w < x, w == x))
                yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  X, Y, Z, W: {real};
  U, V: {integer};
  OddPart: Integer;
begin
  X := {bias} + Integer(A and 31) - 16;
  OddPart := 2 * Integer(B and 31) + 1;
  Y := {source};
  If Odd(K) then X := -X;
  If (K and 2) <> 0 then Y := -Y;
  Z := X {op} Y;
  Move(Z, U, SizeOf(Z));
  W := Z {op2} {operand};
  Move(W, V, SizeOf(W));
  WriteLn(Int64(U), ' ', Int64(V), ' ', Round(Z), ' ', Trunc(Z), ' ', Round(W), ' ', Trunc(W),
          ' ', Ord(W < X), ' ', Ord(W = X));
end;""", results


def prefixes(t, types, vectors):
    """Parallel affine scans in both directions. Recover every coefficient from two serial histories."""
    kinds = [t.name]
    if t.signed:
        kinds.append({8: "Single", 16: "Double", 32: "Extended", 64: "Currency"}[t.bits])
    for kind, n, reverse in product(kinds, (7, 16, 31, 48), (False, True)):
        real = kind != t.name
        results = []
        for a, b, k in vectors:
            zero, one = 0, 1
            row = [None] * (2 * n)
            order = range(n - 1, -1, -1) if reverse else range(n)
            for i in order:
                gain = 1 + ((a ^ i) & 6)
                shift = (a + i * b) ^ (k + i * i)
                if real:
                    gain = 1 if gain & 2 else -1
                    shift = types[0].cast(shift)
                zero = zero * gain + shift
                one = one * gain + shift
                pair = (one - zero, zero)
                row[2 * i:2 * i + 2] = pair if real else map(t.cast, pair)
            results.append(row)

        for layout in ("scalar", "record", "loop"):
            if layout == "scalar":
                gain = [f"M{i}" for i in range(n)]
                shift = [f"D{i}" for i in range(n)]
                declaration = f"var\n  {', '.join(gain + shift)}: {kind};"
            else:
                gain = [f"V[{i}].M" for i in range(n)]
                shift = [f"V[{i}].D" for i in range(n)]
                declaration = f"""type
  TMap = packed record
    M, D: {kind};
  end;
var
  V: array[0..{n - 1}] of TMap;"""
            code, outputs = [], []
            for i, (m, d) in enumerate(zip(gain, shift)):
                delta = f"(A + {i} * B) xor (K + {i * i})"
                if real:
                    code.extend([f"{m} := Integer((A xor {i}) and 2) - 1;", f"{d} := ShortInt({delta}) / 8;"])
                    outputs.extend([f"Trunc({m})", f"Trunc({d} * 8)"])
                else:
                    code.extend([f"{m} := 1 + ((A xor {i}) and 6);", f"{d} := {delta};"])
                    outputs.extend([f"Int64({m})", f"Int64({d})"])

            if layout == "loop":
                declaration += "\n  I, Gap: Integer;"
                sweep = "0 to High(V) - Gap" if reverse else "High(V) downto Gap"
                other = "I + Gap" if reverse else "I - Gap"
                code.append(f"""Gap := 1;
  while Gap < Length(V) do begin
    for I := {sweep} do begin
      V[I].D := V[I].D + V[I].M * V[{other}].D;
      V[I].M := V[I].M * V[{other}].M;
    end;
    Gap := Gap * 2;
  end;""")
            else:
                gap = 1
                while gap < n:
                    for i in (range(n - gap) if reverse else range(n - 1, gap - 1, -1)):
                        j = i + gap if reverse else i - gap
                        code.append(f"{shift[i]} := {shift[i]} + {gain[i]} * {shift[j]};")
                        code.append(f"{gain[i]} := {gain[i]} * {gain[j]};")
                    gap *= 2
            body = "\n  ".join(code)
            output = ", ' ', ".join(outputs)
            yield f"""procedure Form(A, B: {t.name}; K: Integer);
{declaration}
begin
  {body}
  WriteLn({output});
end;""", results


def elimination(t, types, vectors):
    """Solve small systems by fraction-free elimination. Check against permutation sums and Cramer's rule."""
    for n in (3, 4, 5, 6):
        terms = []
        for order in permutations(range(n)):
            inversions = sum(x > y for i, x in enumerate(order) for y in order[i + 1:])
            terms.append(((-1) ** inversions, order))

        def determinant(columns):
            return sum(sign * prod(columns[j][i] for i, j in enumerate(order)) for sign, order in terms)

        results = []
        for a, b, k in vectors:
            columns = []
            for j in range(n + 1):
                column = []
                for i in range(n):
                    raw = (a >> (3 * i + j)) ^ (b >> (2 * j + i)) ^ (k + 5 * i * j + i + j)
                    column.append(0 if i == j and k % 2 else raw % 8 - 3)
                if k % 8 == 0:
                    column[-1] = column[0]
                columns.append(column)
            det = determinant(columns[:n])
            solution = [determinant(columns[:j] + [columns[-1]] + columns[j + 1:n]) if det else 0 for j in range(n)]
            results.append((det, *solution))

        # Coefficients have magnitude at most 4. Even products of two order-six minors fit 53 bits.
        for kind, pivot in product(("Int64", "Double"), ("first", "largest")):
            division = "div" if kind == "Int64" else "/"
            observe = "Trunc" if kind == "Double" else "Int64"
            choose = """while (P < N) and (M[P, C] = 0) do Inc(P);
      If P = N then Exit(0);"""
            if pivot == "largest":
                choose = """for I := C + 1 to N - 1 do
        If Abs(M[I, C]) > Abs(M[P, C]) then P := I;
      If M[P, C] = 0 then Exit(0);"""
            yield f"""procedure Form(A, B: {t.name}; K: Integer);
const
  N = {n};
type
  TRow = array[0..N] of {kind};
var
  M: array[0..N - 1] of TRow;
  X: array[0..N - 1] of {kind};
  I, J: Integer;
  Det: {kind};
  Raw: UInt64;

  function Solve: {kind};
  var
    Temp: TRow;
    C, I, J, P, Sign: Integer;
    Prev: {kind};
  begin
    Sign := 1;
    Prev := 1;
    for C := 0 to N - 1 do begin
      P := C;
      {choose}
      If P <> C then begin
        Temp := M[C];
        M[C] := M[P];
        M[P] := Temp;
        Sign := -Sign;
      end;
      for I := C + 1 to N - 1 do
        for J := C + 1 to N do
          M[I, J] := (M[I, J] * M[C, C] - M[I, C] * M[C, J]) {division} Prev;
      Prev := M[C, C];
    end;
    Result := Prev * Sign;
    for I := N - 1 downto 0 do begin
      X[I] := M[I, N] * Result;
      for J := I + 1 to N - 1 do X[I] := X[I] - M[I, J] * X[J];
      X[I] := X[I] {division} M[I, I];
    end;
  end;

begin
  for I := 0 to N - 1 do
    for J := 0 to N do begin
      Raw := (UInt64(A) shr (3 * I + J)) xor (UInt64(B) shr (2 * J + I)) xor UInt64(K + 5 * I * J + I + J);
      If (I = J) and Odd(K) then M[I, J] := 0 else M[I, J] := Integer(Raw and 7) - 3;
    end;
  If (K and 7) = 0 then M[N - 1] := M[0];
  FillChar(X, SizeOf(X), 0);
  Det := Solve;
  Write({observe}(Det));
  for I := 0 to N - 1 do Write(' ', {observe}(X[I]));
  WriteLn;
end;""", results


COMPOSITIONS = {
    overlaps: 1152, membership: 512, shiftedsets: 8, guards: 640, handoffs: 768,
    limbs: 320, rounding: 1024, prefixes: 288, elimination: 128,
}
