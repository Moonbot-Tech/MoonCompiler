"""Check the value after another operation has observed its sign, width or lifetime."""

from itertools import product


def booleanord(t, types, vectors):
    """True and False fit both byte types. Complement and overload selection tell them apart."""
    for cond, predicate in [
        ("A = A", lambda a, b: True),
        ("A <> A", lambda a, b: False),
        (f"A <= High({t.name})", lambda a, b: True),
        (f"A > High({t.name})", lambda a, b: False),
        ("A < B", lambda a, b: a < b),
        ("Odd(A)", lambda a, b: a % 2 != 0),
    ]:
        rows = []
        for a, b, k in vectors:
            v = int(predicate(a, b))
            # The mask is odd. Clearing bit zero must preserve every higher bit.
            mask = 4095 - 2 * k
            rows.append((1, ~v, mask - v, mask - v))
        for source in (cond, "Flag"):
            init = f"\n  Flag := {cond};" if source == "Flag" else ""
            decl = "\n  Flag: Boolean;" if init else ""
            x = f"Ord({source})"
            yield f"""function Pick_ID(X: ShortInt): Integer; overload;
begin
  Result := 1;
end;

function Pick_ID(X: Byte): Integer; overload;
begin
  Result := 2;
end;

function Pick_ID(X: Integer): Integer; overload;
begin
  Result := 3;
end;

procedure Form(A, B: {t.name}; K: Integer);
var
  Mask: Integer;{decl}
begin
  Mask := 4095 - K * 2;{init}
  WriteLn(Pick_ID({x}), ' ', Int64(not {x}), ' ', Mask and not {x},
          ' ', Mask and not Integer({x}));
end;""", rows
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
begin
  Emit(Int64(not Byte(Ord({cond}))), SizeOf(not Byte(Ord({cond}))));
end;""", [(255 - int(predicate(a, b)), 1) for a, b, _ in vectors]


def zerowidth(t, types, vectors):
    """An operation returning zero must still determine the width of its consumer."""
    kind = types[4 if t.signed else 5] if t.bits < 32 else t
    row = (kind.bits // 8, kind.cast(-1)) * 2
    for op, count in product(("shl", "shr"), ("K", "(K and 7)", "Byte(B)")):
        expr = f"not ({t.name}(0) {op} {count})"
        variable = f"not (Z {op} {count})"
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
var Z: {t.name};
begin
  Z := 0;
  WriteLn(SizeOf({expr}), ' ', Int64({expr}), ' ', SizeOf({variable}), ' ', Int64({variable}));
end;""", [row for _ in vectors]
    if t.bits < 32 or t.name == "Integer":
        # Check width separately: some native compilers mishandle the actual remainder at O+.
        for divisor in ("(-1)", "Integer(-1)"):
            yield f"""procedure Form(A, B: {t.name}; K: Integer);
begin
  Emit(SizeOf(not (A mod {divisor})), SizeOf(not (A mod Integer(B))));
end;""", [(4, 4) for _ in vectors]


def unsignedtails(t, types, vectors):
    """Follow unsigned division through another operation, with and without explicit casts."""
    if t.name != "UInt64":
        return
    for (op, divisor), literal in product((("div", 1), ("mod", -2)), (False, True)):
        d = f"Int64({divisor})" if literal else "D"
        decl = "" if literal else "\nvar D: Int64;"
        init = "" if literal else f"\n  D := {divisor};"
        # The final division consumes either the unsigned bits or a forced signed interpretation.
        for binary, value, apply in [
            ("or", 1, lambda x: x | 1),
            ("xor", 31, lambda x: x ^ 31),
            ("*", 2, lambda x: x * 2),
        ]:
            for last in (2, 3, 16):
                part = f"((A {op} {d}) {binary} {value})"
                rows = []
                for a, _, _ in vectors:
                    quotient, remainder = divmod(a, t.cast(divisor))
                    u = t.cast(apply(quotient if op == "div" else remainder))
                    s = types[-2].cast(u)
                    rows.append((u // last, u // last, (-1 if s < 0 else 1) * (abs(s) // last)))
                yield f"""procedure Form(A, B: UInt64; K: Integer);{decl}
begin{init}
  WriteLn({part} div {last}, ' ', UInt64({part}) div {last}, ' ', Int64({part}) div {last});
end;""", rows


def liverotations(t, types, vectors):
    """Interleave two extrema and rotate live copies across a conditional swap and a call."""
    for real, n, rotation, threshold, minimum_first in product(
        ("Single", "Double"), (4, 8, 12, 16), (1, 2, 3), (0, 2), (False, True)
    ):
        names = [f"V{i}" for i in range(n)]
        ops = [f"{v} := X + {i} * Y;" for i, v in enumerate(names)]
        cmp = ">" if minimum_first else "<"
        for i in range(0, n, 2):
            u, v = names[i:i+2]
            ops += [f"If {u} {cmp} {v} then begin", f"  Tmp := {u};", f"  {u} := {v};", f"  {v} := Tmp;", "end;"]
        ops.append(f"If K > {threshold} then begin")
        for cycle in range(rotation):
            group = names[cycle::rotation]
            ops.append(f"  Tmp := {group[0]};")
            ops.extend(f"  {u} := {v};" for u, v in zip(group, group[1:]))
            ops.append(f"  {group[-1]} := Tmp;")
        ops += ["end;", f"V0 := Delta_ID(V0, V{n-1});"]
        body = "\n  ".join(ops)
        outputs = ", ' ', ".join(f"Trunc({v})" for v in names)
        rows = []
        for a, b, k in vectors:
            seq = [types[1].cast(a) + i * types[0].cast(b) for i in range(n)]
            for i in range(0, n, 2):
                seq[i:i+2] = sorted(seq[i:i+2], reverse=not minimum_first)
            if k > threshold:
                for j in range(rotation):
                    group = seq[j::rotation]
                    seq[j::rotation] = group[1:] + group[:1]
            seq[0] -= seq[-1]
            rows.append(seq)
        yield f"""function Delta_ID(A, B: {real}): {real};
begin
  Result := A - B;
end;

procedure Form(A, B: {t.name}; K: Integer);
var
  X, Y, Tmp, {", ".join(names)}: {real};
begin
  X := Byte(A);
  Y := ShortInt(B);
  {body}
  WriteLn({outputs});
end;""", rows


def maskedstores(t, types, vectors):
    """Check the bits before or after a narrow store, plus the value and its neighbours."""
    if t.bits > 32:
        return
    # For an aliased update, read back through the other name of the same cell.
    stores = [
        ("V", "V", f"V: {t.name};", "", ""),
        ("Cells[J]", "P^", f"Cells: array[0..3] of {t.name};", "Cells[J]", "Cells[J-1], ' ', Cells[J+1]"),
        ("Row.X", "P^", f"Row: packed record L, X, R: {t.name}; end;", "Row.X", "Row.L, ' ', Row.R"),
        ("P^", "Cells[J]", f"Cells: array[0..3] of {t.name};", "Cells[J]", "Cells[J-1], ' ', Cells[J+1]"),
    ]
    top = 1 << (t.bits - 1)
    counts = (("K", lambda k: k), ("(K and 31)", lambda k: k & 31),
              ("(K or 32)", lambda k: k | 32), ("(K or 64)", lambda k: k | 64))
    for (x, read, decl, target, guards), (count, scale), op, before, bit in product(
        stores, counts, ("shl", "shr"), (False, True), (1, top, top | 1, 1 << t.bits)
    ):
        init = ""
        if target:
            decl += f"\n  P: P{t.name}Cell;"
            if target == "Row.X":
                init = "\n  Row.L := B;\n  Row.R := A;"
            else:
                decl += "\n  J: Integer;"
                init = "\n  J := 1 + (K and 1);\n  Cells[J-1] := B;\n  Cells[J+1] := A;"
            init += f"\n  P := @{target};"
        tail = f", ' ', {guards}" if guards else ""
        test = f"Flag := (Int64({x}) and {bit}) <> 0;"
        step = f"{x} := {t.name}(Int64({x}) {op} {count});"
        first, second = (test, step) if before else (step, test)
        rows = []
        for a, b, k in vectors:
            distance = scale(k) % 64
            changed = t.cast(a << distance if op == "shl" else types[-1].cast(a) >> distance)
            seen = a if before else changed
            rows.append((int(bool(seen & bit)), a, changed) + ((b, a) if guards else ()))
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  Old: {t.name};
  {decl}
  Flag: Boolean;
begin{init}
  {x} := A;
  Old := {x};
  {first}
  {second}
  WriteLn(Ord(Flag), ' ', Old, ' ', {read}{tail});
end;""", rows


def shiftpairs(t, types, vectors):
    """Sequential shift counts are masked individually. Preserve narrow source widths."""
    if t.bits >= 32:
        width = t.bits
        mask = (1 << width) - 1
        for first, second in product((1, width // 2, width - 2, width - 1), (1, 2, 3, width // 2, width - 1)):
            rows = []
            for a, _, _ in vectors:
                x = a & mask
                v = x >> (first + second)
                rows.append((v, int(v == 0)))
            yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
  V: {t.name};
begin
  V := (A shr {first}) shr {second};
  Emit(V, Ord(V = 0));
end;""", rows
        for narrow in (u for u in types if not u.signed and u.bits < width):
            gap = width - narrow.bits
            for first, second in product((gap - 1, gap, gap + 1), (1, narrow.bits - 1)):
                rows = []
                for a, b, _ in vectors:
                    rows.append(tuple(narrow.cast((x & mask) >> first) >> second for x in (a, b)))
                yield f"""procedure Form(A, B: {t.name}; K: Integer);
begin
  Emit({narrow.name}(A shr {first}) shr {second}, {narrow.name}(B shr {first}) shr {second});
end;""", rows
    if t.bits >= 16:
        for count in (0, 1, 2, 7):
            yield f"""function Extract_ID(X: {t.name}): Int64;
begin
  Result := Int64(Word((not Byte(X)) shr {count}));
end;

procedure Form(A, B: {t.name}; K: Integer);
begin
  Emit(Extract_ID(A), Extract_ID(B));
end;""", [((~a & 255) >> count, (~b & 255) >> count) for a, b, _ in vectors]


OBSERVATIONS = {
    booleanord: 144, zerowidth: 58, unsignedtails: 36, liverotations: 768, maskedstores: 1536, shiftpairs: 164,
}
