program AtomicOperands;
{$mode delphi}
{$Q+}{$R+}
uses SysUtils;
var
  Target, Before, Calls: LongInt;
  Bytes: ShortInt;
  Words: SmallInt;
  Large: Int64;
  Flags: array[0..1] of Boolean;
function FailingIndex: Integer; noinline;
begin
  Inc(Calls);
  If Calls<>0 then raise Exception.Create('index');
  Result:=0;
end;
begin
  Target:=0;
  Before:=AtomicCmpExchange(Target,2,0,Flags[Target]);
  If (Target<>2) or (Before<>0) or not Flags[0] or Flags[1] then Halt(1);
  Target:=0;
  try
    Before:=AtomicCmpExchange(Target,1,0,Flags[FailingIndex]);
    Halt(2);
  except
    on E: Exception do If (E.Message<>'index') or (Target<>0) or (Calls<>1) then Halt(3);
  end;
  Bytes:=High(ShortInt);
  If (AtomicIncrement(Bytes,1)<>Low(ShortInt)) or (Bytes<>Low(ShortInt)) then Halt(4);
  If (AtomicDecrement(Bytes,1)<>High(ShortInt)) or (Bytes<>High(ShortInt)) then Halt(5);
  Words:=Low(SmallInt);
  If (AtomicDecrement(Words,1)<>High(SmallInt)) or (Words<>High(SmallInt)) then Halt(6);
  Target:=High(LongInt);
  If (AtomicIncrement(Target,1)<>Low(LongInt)) or (Target<>Low(LongInt)) then Halt(7);
  Large:=Low(Int64);
  If (AtomicDecrement(Large,1)<>High(Int64)) or (Large<>High(Int64)) then Halt(8);
  WriteLn('ATOMIC_OPERANDS_PASS');
end.
