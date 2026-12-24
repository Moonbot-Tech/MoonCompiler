"""Keep every consumer observable when arithmetic, comparisons and storage interact."""

from itertools import permutations, product
from random import Random


def ordering(t, types, vectors):
    """Check both operand orders against mathematical order for valid subrange values."""
    high = {8: 10, 16: 700, 32: 70000, 64: 5000000000}[t.bits]
    low = -high if t.signed else 1

    def code(x, y):
        return " + ".join(f"{1 << i} * Ord({x} {op} {y})" for i, op in enumerate(("<", "=", ">", "<=", "<>", ">=")))

    def mask(x, y):
        # For x < y the bits for <, <= and <> must be set together (1 + 8 + 16).
        return 25 if x < y else 42 if x == y else 52

    for other, limit in product(types, (False, True)):
        value = f"High({other.name})" if limit else f"{other.name}(B)"
        constant = (1 << (other.bits - int(other.signed))) - 1
        rows = []
        for a, b, k in vectors:
            x = (low, high, low + (a & 255) % 10, 1)[k % 4]
            y = constant if limit else other.cast(b)
            rows.append((mask(x, y), mask(y, x)))
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
type
  TIndex = {low}..{high};
var
  V: TIndex;
begin
  case K mod 4 of
    0: V := Low(TIndex);
    1: V := High(TIndex);
    2: V := Low(TIndex) + Integer(Byte(A) mod 10);
    else V := 1;
  end;
  Emit({code("V", value)},
       {code(value, "V")});
end;""", rows


def evaluations(t, types, vectors):
    """Eliminating an individual bound must not erase or duplicate calls or exceptions."""
    for complete, outside, reverse, fail_at in product((False, True), (False, True), (False, True), (0, 1, 2)):
        tests = ["ReadValue < 0", "ReadValue > High(Int64)"] if outside else ["ReadValue >= 0", "ReadValue <= High(Int64)"]
        if reverse:
            tests.reverse()
        condition = (" or " if outside else " and ").join(f"({test})" for test in tests)
        rows = []
        for a, _, _ in vectors:
            negative = types[0].cast(a) < 0
            count = 2 if complete or reverse or not negative else 1
            if 0 < fail_at <= count:
                rows.append((fail_at, -1))
            else:
                rows.append((count, int(negative == outside)))
        yield f"""{{$B{"+" if complete else "-"}}}
procedure Form(A, B: {t.name}; K: Integer);
var
  Calls, State: Integer;

  function ReadValue: Int64;
  begin
    Inc(Calls);
    If Calls = {fail_at} then raise ERangeError.Create('read');
    Result := ShortInt(A);
  end;

begin
  Calls := 0;
  try
    State := Ord({condition});
  except
    on ERangeError do State := -1;
  end;
  Emit(Calls, State);
end;
{{$B-}}""", rows


def versions(t, types, vectors):
    """Fork a computed extremum. Keep the old and updated copies live across calls."""
    for real, count, copies, variant in product(("Single", "Double"), (5, 9, 12, 16), (2, 4), range(4)):
        rng = Random(f"{t.name}:{count}:{copies}:{variant}")
        names = [f"V{i}" for i in range(count)]
        rng.shuffle(names)
        cut = count - copies
        order = list(range(count))
        rng.shuffle(order)
        ops = [f"{v} := Data[{i}];" for i, v in enumerate(names[:cut])]
        pivot = names[cut - 1]
        ops.append(f"for I := 0 to N do If Data[I] {'>' if variant & 1 else '<'} {pivot} then {pivot} := Data[I];")
        if variant & 2:
            ops.append("If N > 0 then Bump_ID(N);")
        ops.extend(f"{names[i]} := {names[i - 1]};" for i in range(cut, count))
        for j, i in enumerate(order):
            v = names[i]
            ops.append((f"{v} := Bump_ID({v});", f"If N > 1 then {v} := {v} - 1;",
                        f"for I := 1 to N do {v} := {v} + I;", f"{v} := {v} + {names[j-1]};")[j % 4])
        ops.extend(f"Data[{i}] := {names[i]};" for i in order)
        body = "\n  ".join(ops)
        rows = []
        for a, b, k in vectors:
            n = k % 4
            data = [types[0].cast(a) + i * types[0].cast(b) for i in range(count)]
            choose = max if variant & 1 else min
            extremum = choose([data[cut - 1], *data[:n+1]])
            state = data[:cut-1] + [extremum] * (copies + 1)
            for j, i in enumerate(order):
                state[i] += (2, -int(n > 1), n * (n + 1) // 2, state[j-1])[j % 4]
            rows.append(tuple(state))
        outputs = ", ' ', ".join(f"Trunc(Data[{i}])" for i in range(count))
        yield f"""function Bump_ID(X: {real}): {real}; {{$IFDEF FPC}}noinline;{{$ENDIF}}
begin
  Result := X + 2;
end;

procedure Update_ID(var Data: array of {real}; N: Integer);
var
  {', '.join(sorted(names))}: {real};
  I: Integer;
begin
  {body}
end;

procedure Form(A, B: {t.name}; K: Integer);
var
  Data: array[0..{count-1}] of {real};
  I: Integer;
begin
  for I := 0 to High(Data) do Data[I] := ShortInt(A) + I * ShortInt(B);
  Update_ID(Data, K mod 4);
  WriteLn({outputs});
end;""", rows


def shiftjoins(t, types, vectors):
    """Check a store, the pre-store value and the signed branches after reloading it."""
    for dest in types:
        if dest.bits == 64:
            continue
        top = 1 << dest.bits
        rows = []
        for a, _, _ in vectors:
            narrowed = dest.cast((a % top) // 2 + top // 2)
            rows.append((narrowed, int(narrowed < 0)))
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  X: {dest.name};
begin
  X := {dest.name}((UInt64(A) or {top}) shr 1);
  Emit(X, Ord(X < 0));
end;""", rows

    for dest, count, direction in product(types, ("K", "K + 32", "K xor 63"), ("shr", "shl")):
        rows = []
        for a, b, k in vectors:
            shift = {"K": k, "K + 32": k + 32, "K xor 63": k ^ 63}[count] % 64
            bits = (a & ((1 << 64) - 1)) | (1 << 40)
            shifted = bits >> shift if direction == "shr" else bits << shift
            stored = dest.cast(shifted)
            rows.append((shifted, stored, int(stored < 0) + 2 * int(stored == 0), 0xA5, b))
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  Wide: UInt64;
  Row: T{dest.name}Row;
  Sign: Integer;
begin
  Row.Tag := $A5;
  Wide := (UInt64(A) or (UInt64(1) shl 40)) {direction} (({count}) and 63);
  Row.Value := {dest.name}(Wide);
  Sign := 0;
  If Row.Value < 0 then Inc(Sign);
  If Row.Value = 0 then Inc(Sign, 2);
  WriteLn(Int64(Wide), ' ', Int64(Row.Value), ' ', Sign, ' ', Row.Tag, ' ', Int64(B));
end;""", rows


def narrowcmp(t, types, vectors):
    """Changing the comparison width must not make distinct values compare equal."""
    if t.signed or t.bits > 16:
        return
    top = 1 << t.bits
    for delta, mask, limit in product((0, 1, top // 2, top - 1), (False, True),
                                      (-top // 2, -16, -1, 0, 1, top // 2, top - 1)):
        expr = f"(Integer(V) and {top - 16})" if mask else "Integer(V)"
        calc = f"{expr} - {delta}" if delta else expr
        rows = []
        for a, _, _ in vectors:
            x = (a - a % 16 if mask else a) - delta
            rows.append((int(x == limit), int(x < limit), int(x > limit)))
        yield f"""function Equal_ID(var V: {t.name}): Boolean;
begin
  Result := {calc} = {limit};
end;

procedure Form(A, B: {t.name}; K: Integer);
var
  V: {t.name};
begin
  V := A;
  WriteLn(Ord(Equal_ID(V)), ' ', Ord({calc} < {limit}), ' ', Ord({limit} < {calc}));
end;""", rows
    for limit in (-top // 2, -1, 0, top // 2, top - 1):
        yield f"""function Load_ID(V: Integer): {t.name}; {{$IFDEF FPC}}noinline;{{$ENDIF}}
begin
  Result := {t.name}(V);
end;

function Select_ID(V: Integer): Integer; {{$IFDEF FPC}}noinline;{{$ENDIF}}
begin
  Result := Integer(Load_ID(V));
  If Result = {limit} then Inc(Result);
end;

procedure Form(A, B: {t.name}; K: Integer);
begin
  Emit(Select_ID(A), Select_ID(B));
end;""", [(a + (a == limit), b + (b == limit)) for a, b, _ in vectors]


def quotientpeers(t, types, vectors):
    """Compare mixed division to narrower operands, then explicitly request signed order."""
    if t != types[-1]:
        return
    for peer, modulo, literal, checked in product(types[:-2], (False, True), (False, True), ("+", "-")):
        d = -2 if modulo else 1
        divisor = f"Int64({d})" if literal else "D"
        expr = f"(A {'mod' if modulo else 'div'} {divisor})"
        rows = []
        for a, b, _ in vectors:
            x = a % t.cast(d) if modulo else a
            y = t.cast(peer.cast(b))
            rows.append((int(x < y), int(y > x), int(x == y), 0, int(types[-2].cast(x) < 0)))
        yield f"""{{$R{checked}}}{{$Q{checked}}}
procedure Form(A, B: UInt64; K: Integer);
var
  D: Int64;
  Y: {peer.name};
begin
  D := {d};
  Y := {peer.name}(B);
  WriteLn(Ord({expr} < Y), ' ', Ord(Y > {expr}), ' ', Ord({expr} = Y), ' ',
          Ord({expr} < {peer.name}(0)), ' ', Ord(Int64({expr}) < 0));
end;
{{$R-}}{{$Q-}}""", rows


def inplacecounts(t, types, vectors):
    """Narrow a wide shift back into its own field. Preserve both adjacent bytes."""
    if t.bits >= 64:
        return
    counts = [("32", lambda k: 32), ("63", lambda k: 63), ("K + 32", lambda k: k + 32),
              ("K and 31", lambda k: k & 31), ("K or 32", lambda k: k | 32)]
    for op, (count, evaluate) in product(("shr", "shl"), counts):
        rows = []
        for a, b, k in vectors:
            n = evaluate(k)
            x = types[-1].cast(a)
            value = t.cast(x >> n if op == "shr" else x << n)
            rows.append((value, int(value == 0), int(value < a), 37, b & 255))
        yield f"""type Row_ID = packed record
  Head: Byte;
  Value: {t.name};
  Tail: Byte;
end;
procedure Update_ID(var R: Row_ID; K: Integer); {{$IFDEF FPC}}noinline;{{$ENDIF}}
begin
  R.Value := {t.name}(Int64(R.Value) {op} ({count}));
end;
procedure Form(A, B: {t.name}; K: Integer);
var R: Row_ID;
begin
  R.Head := 37;
  R.Value := A;
  R.Tail := Byte(B);
  Update_ID(R, K);
  WriteLn(Int64(R.Value), ' ', Ord(R.Value = 0), ' ', Ord(R.Value < A), ' ', R.Head, ' ', R.Tail);
end;""", rows


def arithmeticpaths(t, types, vectors):
    """Observe the consumer after a type, mask or operand changed representation."""
    if t.name != "UInt64":
        return
    # The visible type is Int64. Check the unsigned bits before a cast, and signed division after it.
    # Check_ID returns 0 for zero, 1 for overflow and 2 for an unexpected nonzero result.
    for suffix, transform in [
        ("", lambda x: x), (" div 1", lambda x: x), (" div UInt64(1)", lambda x: x),
        (" div 2", lambda x: x // 2), (" mod 5", lambda x: x % 5),
        (" shl 1", lambda x: t.cast(x << 1)), (" shr 1", lambda x: x >> 1),
    ]:
        expr = f"((U + I){suffix})"
        rows = []
        for a, b, _ in vectors:
            x = transform((a & 4095) + (b & 6))
            bits = t.cast(-x)
            rows.append((bits // 2, bits % 5, int(bits < 3), -(x // 2), int(x != 0)))
        yield f"""{{$Q+}}{{$R+}}
function Check_ID(U: UInt64; I: Integer): Integer;
var X: Int64;
begin
  try
    X := -{expr};
    Result := Ord(X <> 0) * 2;
  except
    on E: EIntOverflow do Result := 1;
  end;
end;
{{$Q-}}{{$R-}}
procedure Form(A, B: UInt64; K: Integer);
var U: UInt64; I: Integer;
begin
  U := A and 4095;
  I := Integer(B and 6);
  WriteLn((-{expr}) div 2, ' ', (-{expr}) mod 5, ' ', Ord((-{expr}) < 3), ' ',
          (-Int64({expr})) div 2, ' ', Check_ID(U, I));
end;""", rows

    for name, delta in (("Pred", -1), ("Succ", 1)):
        rows = []
        for a, b, _ in vectors:
            x = t.cast(a + (b & 1) - 1 + delta)
            rows.append((x // 2, x % 5, x // 2))
        yield f"""procedure Form(A, B: UInt64; K: Integer);
var I: Integer;
begin
  I := Integer(B and 1) - 1;
  WriteLn({name}(A + I) div 2, ' ', {name}(A + I) mod 5, ' ', ((A + I) + ({delta})) div 2);
end;""", rows

    # ByteBool and WordBool True carry all ones. Do not inject raw data into Boolean.
    for kind in ("ByteBool", "WordBool"):
        for mask in (1, 255):
            rows = []
            for a, _, _ in vectors:
                x = -int(bool(a))
                rows.append((x & ~mask, x ^ ~mask, int((x & ~mask) == 0), x & ~mask))
            yield f"""procedure Form(A, B: UInt64; K: Integer);
var Flag: {kind}; M: Integer;
begin
  Flag := A <> 0;
  M := {mask};
  WriteLn(Int64(Ord(Flag) and not {mask}), ' ', Int64(Ord(Flag) xor not {mask}), ' ',
          Ord((Ord(Flag) and not {mask}) = 0), ' ', Int64(Ord(Flag) and not M));
end;""", rows

    # A negative bound settles the comparison, but both operand calls must run.
    for kind, checked, reverse, bound, amount in product(
            ("plain", "managed", "array"), "+-", (False, True), (-1, 9), (1, -1)):
        if kind == "array":
            fields = "array[1..3] of Integer"
            item = "[Index_ID]"
            init = f"  Result[1] := {amount};"
            index = """function Index_ID: Integer;
begin
  Trace_ID := Trace_ID * 10 + 2;
  Result := 1;
end;
"""
            trace = 321 if reverse else 132
        else:
            fields = "record Amount: Integer; end"
            item = ".Amount"
            init = f"  Result.Amount := {amount};"
            if kind == "managed":
                fields = "record Amount: Integer; Name: UnicodeString; end"
                init += "\n  Result.Name := 'item';"
            index = ""
            trace = 21 if reverse else 12
        value = f"UInt64(A + Read_ID{item})"
        expr = f"{value} < Bound_ID" if reverse else f"Bound_ID > {value}"
        rows = []
        for a, _, _ in vectors:
            total = a + t.cast(amount)
            overflow = bound >= 0 and total >= (1 << 64)
            rows.append((2 if overflow else int(total < bound), trace))
        yield f"""{{$Q+}}{{$R{checked}}}
type Info_ID = {fields};
var Trace_ID: Integer;
function Bound_ID: Integer;
begin
  Trace_ID := Trace_ID * 10 + 1;
  Result := {bound};
end;
{index}function Read_ID: Info_ID;
begin
  Trace_ID := Trace_ID * 10 + {3 if index else 2};
{init}
end;
procedure Form(A, B: UInt64; K: Integer);
var X: Integer;
begin
  Trace_ID := 0;
  try
    X := Ord({expr});
  except
    on E: EIntOverflow do X := 2;
    on E: ERangeError do X := 3;
  end;
  Emit(X, Trace_ID);
end;
{{$Q-}}{{$R-}}""", rows


def overloadcalls(t, types, vectors):
    """Move the two competing arguments while keeping all other parameters exact."""
    if t.name != "UInt64":
        return
    neighbors = (("Integer", "K"), ("Int64", "S"), ("UInt64", "A"), ("AnsiString", "AnsiString('tag')"))
    for length in (2, 3, 4):
        for x, y in permutations(range(length), 2):
            for neighbor, arg in (neighbors[:1] if length == 2 else neighbors):
                for signed, reverse in product((False, True), repeat=2):
                    if signed:
                        # Only the first signature can take the constant.
                        choices = (("UInt64", "Integer"), ("Integer", "UInt64"))
                        first, second = "High(Int64)", "S"
                        rows = [(1, (1 << 63) - 1, (b & 255) - 128) for _, b, _ in vectors]
                    else:
                        # A folded Int64 literal must not force a UInt64 tick through Int64.
                        choices = (("Integer", "UInt64"), ("Int64", "Int64"))
                        first, second = "Abs(UInt64(1))", "TTick_ID(A)"
                        rows = [(1, 1, a) for a, _, _ in vectors]

                    def positions(left, right, common):
                        values = [common] * length
                        values[x], values[y] = left, right
                        return values

                    declarations = []
                    for label, signature in enumerate(choices, 1):
                        params = positions(*signature, neighbor)
                        formal = "; ".join(f"V{i}: {kind}" for i, kind in enumerate(params))
                        declarations.append(f"""procedure Pick_ID({formal}); overload;
begin
  WriteLn({label}, ' ', Int64(V{x}), ' ', Int64(V{y}));
end;
""")
                    if reverse:
                        declarations.reverse()
                    actual = ", ".join(positions(first, second, arg))
                    yield f"""type TTick_ID = type UInt64;
{''.join(declarations)}
procedure Form(A, B: UInt64; K: Integer);
var S: Int64;
begin
  S := Integer(B and 255) - 128;
  Pick_ID({actual});
end;""", rows


CONSUMERS = {ordering: 128, evaluations: 192, versions: 512, shiftjoins: 432, narrowcmp: 122, quotientpeers: 48,
             inplacecounts: 60, arithmeticpaths: 61, overloadcalls: 296}
