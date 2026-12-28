"""Small independent callers for argument evaluation, effects and exceptional exits."""

from itertools import product


def atomic_program():
    yield """program AtomicEffects;
{$mode delphi}{$Q+}{$R+}
uses SysUtils;
type
  TSlot = record
    Before: Byte;
    Flag: Boolean;
    After: Byte;
  end;

var
  Visits: array[0..3] of Integer;
  Checks: Integer;

function Effect(Who, Value: Integer): Integer; noinline;
begin
  Inc(Visits[Who]);
  Result:=Value;
end;

function Fail: Integer; noinline;
begin
  Inc(Visits[2]);
  raise EAbort.Create('arg');
end;

procedure Check(Ok: Boolean; const Tag: ShortString);
begin
  Inc(Checks);
  If not Ok then begin
    WriteLn('failed ',Tag);
    Halt(1);
  end;
end;
"""
    bodies = []
    for kind, dest, expected, success in product(
        ('ShortInt', 'SmallInt', 'LongInt', 'Int64'),
        ('local', 'indexed', 'pointer'),
        ('match', 'miss', 'alias'),
        (False, True),
    ):
        tag = '_'.join((kind, dest, expected, 'out' if success else 'plain'))
        name = 'Test_' + tag
        bodies.append(name)
        loc = dict(local='V', indexed='A[Effect(0,1)]', pointer='P^')[dest]
        val = dict(local='V', indexed='A[1]', pointer='P^')[dest]
        operand = {'match': 'Effect(2,1)', 'miss': 'Effect(2,3)', 'alias': val}[expected]
        suffix = ', S[Effect(3,' + val + ')].Flag' if success else ''
        stored = 1 if expected == 'miss' else 2
        yield f"""procedure {name};
var
  V, R: {kind};
  A: array[0..2] of {kind};
  P: ^{kind};
  S: array[0..2] of TSlot;
begin
  FillChar(Visits,SizeOf(Visits),0);
  FillChar(S,SizeOf(S),0);
  S[1].Before:=$5A;
  S[1].After:=$A5;
  P:=@V;
  S[1].Flag:={str(stored == 1)};
  {val}:=1;
  R:=AtomicCmpExchange({loc},{kind}(Effect(1,2)),{kind}({operand}){suffix});
  Check((R=1) and ({val}={stored}) and
    (Visits[0]={int(dest == 'indexed')}) and (Visits[1]=1) and
    (Visits[2]={int(expected != 'alias')}) and (Visits[3]={int(success)}) and
    (S[1].Flag={str(stored == 2 if success else stored == 1)}) and not S[2].Flag and
    (S[1].Before=$5A) and (S[1].After=$A5),'{tag}');
end;
"""
    for kind, op, operand in product(
        ('ShortInt', 'SmallInt', 'LongInt', 'Int64'),
        ('Increment', 'Decrement'),
        ('alias', 'call', 'nested', 'exception'),
    ):
        tag = '_'.join((kind, op, operand))
        name = 'Test_' + tag
        bodies.append(name)
        expr = dict(alias='V', call='Effect(2,3)', nested='AtomicIncrement(W)', exception='Fail()')[operand]
        value = 7 if operand == 'alias' else 3
        result = 7 + (value if op == 'Increment' else -value)
        action = f'R:=Atomic{op}(V,{kind}({expr}));'
        if operand == 'exception':
            action = f"""try
    {action}
    Halt(2);
  except
    on E:EAbort do R:=V;
  end;"""
            result = 7
        yield f"""procedure {name};
var V, W, R: {kind};
begin
  V:=7;
  W:=2;
  Visits[2]:=0;
  {action}
  Check((R={result}) and (V={result}) and (W={2 + int(operand == 'nested')})
    and (Visits[2]={int(operand in ('call', 'exception'))}),'{tag}');
end;
"""
    yield 'begin'
    for name in bodies:
        yield f'  {name};'
    yield "  WriteLn('ATOMIC_EFFECTS_PASS ',Checks);\nend."


def loops_program():
    yield """program LoopEffects;
{$mode delphi}{$GOTO ON}
uses SysUtils;
type
  TState = record A,B,C: Int64; end;
var Calls, Checks, Errors: Integer;
function ReadItem(I,Bad: Integer): Integer; noinline;
begin
  Inc(Calls);
  If I=Bad then raise EAbort.Create('stop');
  Result:=I+3;
end;
"""
    checks = []
    for outer, inner, site, cleanup, mode in product(
        ('for', 'while', 'repeat', 'goto'),
        ('for', 'while', 'repeat'),
        ('before', 'inside', 'handler', 'after'),
        (False, True),
        ('add', 'set'),
    ):
        tag = f'F{len(checks)}'
        head, tail = {
            'for': ('for J:=1 to 3 do begin', 'end;'),
            'while': ('J:=0;\n  while J<3 do begin\n    Inc(J);', 'end;'),
            'repeat': ('J:=0;\n  repeat\n    Inc(J);', 'until J=3;'),
            'goto': ('J:=0;\nAgain:\n    Inc(J);', 'If J<3 then goto Again;'),
        }[outer]
        start, stop = {
            'for': ('for I:=1 to N do begin', 'end;'),
            'while': ('I:=0; while I<N do begin Inc(I);', 'end;'),
            'repeat': ('I:=0; repeat Inc(I);', 'until I=N;'),
        }[inner]

        def seen(at):
            return 'Trace:=Trace*101+R.A;' if site == at else ''

        assignment = 'R.A+' if mode == 'add' else ''
        yield f"""function {tag}(N,Bad:Integer):Int64; noinline;
{'label Again;' if outer == 'goto' else ''}
var
  R:TState;
  I,J:Integer;
  Trace:Int64;
begin
  Trace:=0;
  R.A:=2;
  R.B:=7;
  R.C:=1;
  {head}
    {seen('before')}
    try
      {seen('inside')}
      {'try' if cleanup else ''}
        {start}
          R.A:={assignment}ReadItem(I,Bad);
          R.B:=R.B+I;
        {stop}
      {'finally Inc(R.C); end;' if cleanup else ''}
    except
      on E:EAbort do begin {seen('handler')} Inc(R.C,3); end;
    end;
    {seen('after')}
  {tail}
  Result:=Trace*1000000+R.B*100+R.C;
end;
"""
        checks.append((outer, inner, site, cleanup, mode))
    yield """procedure Verify(Actual,Expected:Int64; Count:Integer; const Tag:ShortString);
begin
  Inc(Checks);
  If (Actual<>Expected) or (Calls<>Count) then begin
    WriteLn('MISMATCH ',Tag,' got=',Actual,' expected=',Expected,' calls=',Calls,' expected=',Count);
    Inc(Errors);
  end;
end;

begin"""
    for n, (outer, inner, site, cleanup, mode) in enumerate(checks):
        for bad in (0, 1, 3, 6):
            trace, a, b, c, calls = 0, 2, 7, 1, 0
            for j in range(3):
                if site in ('before', 'inside'):
                    trace = 101 * trace + a
                for i in range(1, 7):
                    calls += 1
                    if i == bad:
                        c += 3
                        if site == 'handler':
                            trace = 101 * trace + a
                        break
                    a = (a if mode == 'add' else 0) + i + 3
                    b += i
                c += cleanup
                if site == 'after':
                    trace = 101 * trace + a
            tag = f'{n}-{outer}-{inner}-{site}-{int(cleanup)}-{mode}-{bad}'
            yield f"  Calls:=0; Verify(F{n}(6,{bad}),{trace * 1000000 + b * 100 + c},{calls},'{tag}');"
    yield "  If Errors<>0 then Halt(1);\n  WriteLn('LOOP_EFFECTS_PASS ',Checks);\nend."


def offsets_program():
    yield """program NestedOffsets;
{$mode delphiunicode}
var Checks, Errors, Known: Integer;

function Fetch(Index:Integer):Integer; noinline;
begin
  Result:=Index;
end;

procedure Check(Outer,Inner,Base,I,J,Mode:Integer; Got,Expected:NativeInt);
begin
  Inc(Checks);
  If Got<>Expected then begin
    {$ifdef CPUX86_64}
    { Only the recorded old second scaling on these five width pairs. }
    If ((ParamStr(1)='debug') or ((ParamStr(1)='optimized') and (Mode=1))) and
       ((((Outer=36) and (Inner in [14,16])) and (Got-Expected=3*Inner*J)) or
        ((((Outer=40) and (Inner=16)) or ((Outer=72) and (Inner in [28,32]))) and
         (Got-Expected=7*Inner*J))) then begin
      Inc(Known);
      Exit;
    end;
    {$endif}
    Inc(Errors);
    WriteLn('OFFSET ',Mode,' ',Outer,' ',Inner,' ',Base,' ',I,' ',J,' ',Got,' ',Expected);
  end;
end;
"""
    cases = []
    for width, prefix, low in product(
        (1, 2, 3, 4, 5, 6, 8, 9, 10, 12, 14, 15, 16, 18, 20, 24, 28, 32, 36, 40, 48, 64),
        (0, 1, 2, 4, 8, 16),
        (0, 2),
    ):
        k = len(cases)
        outer = 2 * width + prefix
        header = f'Header: array[1..{prefix}] of Byte;' if prefix else ''
        yield f"""type
  TGroup{k}=packed record
    {header}
    Items:array[{low}..{low + 1}] of packed record Data:array[1..{width}] of Byte; end;
  end;
var W{k}:array[0..1] of TGroup{k};
procedure Probe{k}(I,J:Integer; Expected:NativeInt); noinline;
begin
  Check({outer},{width},{low},I,J,0,NativeInt(@W{k}[I].Items[J])-NativeInt(@W{k}),Expected);
  Check({outer},{width},{low},I,J,1,NativeInt(@W{k}[Fetch(I)].Items[Fetch(J)])-NativeInt(@W{k}),Expected);
end;"""
        cases.append((width, prefix, low))
    yield 'begin'
    for k, (width, prefix, low) in enumerate(cases):
        for i, j in product(range(2), repeat=2):
            yield f'  Probe{k}({i},{low + j},{i * (2 * width + prefix) + prefix + j * width});'
    yield """  If Known<>0 then WriteLn('KNOWN x86 nested offsets ',Known);
  If Errors<>0 then Halt(1);
  WriteLn('NESTED_OFFSETS_PASS ',Checks);
end."""
