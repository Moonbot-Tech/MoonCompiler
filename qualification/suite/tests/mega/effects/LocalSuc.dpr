program LocalSuc;
{$mode delphi}{$R+}{$Q+}
type
 TFlags=record
  F,G:Boolean;
 end;
function Doit(Val:Integer):Integer;noinline;
var
  T:LongInt;Flag:Boolean;Flags:TFlags;R:Integer;
begin
  T:=Val;Flag:=True; Flags.F:=True;Flags.G:=False;
  R:=AtomicCmpExchange(T,11,Val,Flag);
  if not Flag or (R<>Val) then Halt(1);
  R:=AtomicCmpExchange(T,12,11,Flags.G);
  if not Flags.G or not Flags.F or (R<>11) then Halt(2);
  R:=AtomicCmpExchange(T,13,11,Flags.F);
  if Flags.F or not Flags.G or (R<>12) then Halt(3);
  Result:=T;
end;
begin
 If Doit(8)<>12 then Halt(4);
 Writeln('LOCAL_CAS_OK');
end.
