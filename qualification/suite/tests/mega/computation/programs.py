"""Build a short typed Pascal program and its executable arithmetic model together."""

import operator
from random import Random
from textwrap import indent


BINARY = [
    ("+", operator.add), ("-", operator.sub), ("*", operator.mul),
    ("and", operator.and_), ("or", operator.or_), ("xor", operator.xor),
]
RELATIONS = [
    ("=", operator.eq), ("<>", operator.ne), ("<", operator.lt),
    ("<=", operator.le), (">", operator.gt), (">=", operator.ge),
]
REAL = ("Single", "Double", "Currency")


def generated(t, types, vectors, seed):
    """Build each procedure from typed expressions and statements. Observe every output."""
    i8, u8, i16, _, i32, *_ = types
    choices = [*types, *REAL, "Boolean", "AnsiChar", "TPhase", "AnsiString"]
    for variant in range(128):
        rng = Random(f"{seed}:{t.name}:{variant}")
        size = rng.choice((1, 2, 3, 4, 5, 8, 12, 16))
        fields = [t] + rng.choices(choices, k=size - 1)
        rng.shuffle(fields)
        layout = rng.choice(("locals", "record", "params"))
        prefix = "S." if layout == "record" else ""
        # Runtime arguments and the loop index are read-only in the generated statements.
        variables = [("A", t), ("B", t), ("K", i32), ("I", i32)]
        variables += [(f"{prefix}V{i}", kind) for i, kind in enumerate(fields)]

        def expression(kind, depth):
            """Every subtree returns the declared ordinal, including after an unchecked wrap."""
            def cast(text, evaluate):
                return f"{kind.name}({text})", lambda s: kind.cast(evaluate(s))

            if not depth:
                i = rng.randrange(len(variables))
                name, declared = variables[i]
                read = operator.itemgetter(i)
                if declared == "AnsiString":
                    return cast(f"Length({name})", lambda s: len(s[i]))
                if declared in REAL:
                    return cast(f"Trunc({name} * 8)", read)
                if declared in ("Boolean", "AnsiChar", "TPhase"):
                    return cast(f"Ord({name})", read)
                return (name, read) if kind == declared else cast(name, read)

            form = rng.randrange(12)
            if form == 0:
                inner_kind = rng.choice(types)
                inner, read = expression(inner_kind, depth - 1)
                return cast(f"not {inner}", lambda s: inner_kind.cast(~read(s)))
            left, lhs = expression(kind, depth - 1)
            if form == 1:
                return cast(f"not {left}", lambda s: ~lhs(s))
            if form == 2:
                return cast(f"{left} shl (K and {kind.bits-1})", lambda s: lhs(s) << (s[2] % kind.bits))
            if form == 3:
                unsigned = kind.unsigned()
                return cast(f"{unsigned.name}({left}) shr (K and {kind.bits-1})",
                            lambda s: unsigned.cast(lhs(s)) >> (s[2] % kind.bits))
            if form == 4:
                return cast(f"Round(SmallInt({left}) * 0.25)", lambda s: round(i16.cast(lhs(s)) / 4))
            right, rhs = expression(kind, rng.randrange(depth))
            if form == 5:
                # Keep the divisor positive even after narrowing. Pascal truncates towards zero.
                return cast(f"{left} div (({right} and 31) + 1)",
                            lambda s: trunc_div(lhs(s), 1 + rhs(s) % 32))
            op, apply = BINARY[form - 6]
            return cast(f"{left} {op} {right}", lambda s: apply(lhs(s), rhs(s)))

        def condition():
            kind = rng.choice(types)
            left, lhs = expression(kind, rng.randrange(2))
            right, rhs = expression(kind, rng.randrange(2))
            relation, test = rng.choice(RELATIONS)
            return f"{left} {relation} {right}", lambda s: test(lhs(s), rhs(s))

        def change(index, depth):
            target, kind = variables[index]
            if kind == "Boolean":
                test, compare = condition()
                return f"{target} := {target} xor ({test});", lambda s: s[index] ^ compare(s)
            if kind in REAL:
                # State is in eighths. All steps are exact in each of the three Pascal formats.
                v, read = expression(i8, depth)
                op = rng.choice(("+", "-", "abs"))
                if op == "abs":
                    return f"{target} := Abs({target} - {v} / 8);", lambda s: abs(s[index] - read(s))
                apply = operator.add if op == "+" else operator.sub
                return f"{target} := {target} {op} {v} / 8;", lambda s: apply(s[index], read(s))
            if kind in ("TPhase", "AnsiChar", "AnsiString"):
                v, read = expression(u8, depth)
                if kind == "AnsiString":
                    code = f"{target} := Copy({target} + AnsiChar(65 + {v} mod 26), 1, 16);"
                    return code, lambda s: (s[index] + chr(65 + read(s) % 26))[:16]
                mask = 3 if kind == "TPhase" else 255
                code = f"{target} := {kind}((Ord({target}) + {v}) and {mask});"
                return code, lambda s: (s[index] + read(s)) & mask
            value, read = expression(kind, depth)
            op, apply = rng.choice(BINARY)
            if op in ("+", "-") and rng.randrange(2):
                name = "Inc" if op == "+" else "Dec"
                code = f"{name}({target}, {value});"
            else:
                code = f"{target} := {target} {op} {value};"
            return code, lambda s: kind.cast(apply(s[index], read(s)))

        complexity = rng.randint(1, 3)
        source = []
        model = []
        for n in range(size + rng.randrange(2 * complexity + 1)):
            index = 4 + n % size
            statement = change(index, rng.randint(0, complexity))
            if rng.randrange(3) == 0:
                statement = branch(condition(), statement, change(index, rng.randrange(2)))
            source.append(statement[0])
            model.append((index, statement[1]))
        limit = rng.randint(2, 5)
        header, footer = rng.choice([
            (f"for I := 1 to {limit} do begin", "end;"),
            (f"I := 0;\nwhile I < {limit} do begin\n  Inc(I);", "end;"),
            ("I := 0;\nrepeat\n  Inc(I);", f"until I = {limit};"),
        ])
        stop, should_stop = condition()
        guard = rng.choice(("Break", "Continue"))
        source.insert(0, f"If (I > 1) and ({stop}) then {guard};")
        body = header + "\n" + indent("\n".join(source), "  ") + "\n" + footer

        declarations = []
        initialize = []
        output = []
        starts = []
        for i, (name, kind) in enumerate(variables[4:]):
            declared = kind if isinstance(kind, str) else kind.name
            declarations.append(f"V{i}: {declared};")
            arg = i % 3
            raw = variables[arg][0]
            if kind in REAL:
                initial, observe, convert = f"ShortInt({raw}) / 8", f"Trunc({name} * 8)", i8.cast
            elif kind == "Boolean":
                initial, observe, convert = f"Odd({raw})", f"Ord({name})", lambda x: x % 2
            elif kind == "AnsiString":
                initial, observe, convert = "'X'", name, lambda x: "X"
            elif kind == "AnsiChar":
                initial, observe, convert = f"AnsiChar(Byte({raw}))", f"Ord({name})", u8.cast
            elif kind == "TPhase":
                initial, observe, convert = f"TPhase({raw} and 3)", f"Ord({name})", lambda x: x % 4
            else:
                initial, observe, convert = f"{declared}({raw})", f"Int64({name})", kind.cast
            initialize.append(f"{name} := {initial};")
            output.append(observe)
            starts.append((arg, convert))
        results = []
        for args in vectors:
            state = [*args, 0, *(convert(args[arg]) for arg, convert in starts)]
            for i in range(1, limit + 1):
                state[3] = i
                if i > 1 and should_stop(state):
                    if guard == "Break":
                        break
                    continue
                for index, evaluate in model:
                    state[index] = evaluate(state)
            results.append(state[4:])

        locals_text = "\n".join(declarations)
        if layout == "record":
            locals_text = "S: packed record\n" + indent(locals_text, "  ") + "\nend;"
        if layout == "params":
            params = "; ".join("var " + decl[:-1] for decl in declarations)
            arguments = ", ".join(name for name, _ in variables[4:])
            locals_text += f"""

procedure Update({params});
var
  I: Integer;
begin
{indent(body, '  ')}
end;"""
            body = f"Update({arguments});"
        else:
            locals_text += "\nI: Integer;"
        output_text = ", ' ', ".join(output)
        code = "\n".join([*initialize, body, f"WriteLn({output_text});"])
        yield f"""procedure Form(A, B: {t.name}; K: Integer);
var
{indent(locals_text, '  ')}
begin
{indent(code, '  ')}
end;""", results


def trunc_div(a, b):
    return abs(a) // b * (-1 if a < 0 else 1)


def branch(test, first, second):
    condition, evaluate = test
    code = f"If {condition} then begin\n  {first[0]}\nend else begin\n  {second[0]}\nend;"
    return code, lambda s: first[1](s) if evaluate(s) else second[1](s)
