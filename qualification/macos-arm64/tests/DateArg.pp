program DateArg;
{$mode objfpc}
uses SysUtils, Variants;
var
  V: Variant;
procedure Store(const X: Variant); noinline;
begin
  V:=X;
end;
procedure WriteDate(const D: TDateTime); noinline;
begin
  Store(D);
end;
begin
  WriteDate(45351);
  WriteLn('date=',TVarData(V).VDate:0:1,' type=',VarType(V));
  If (VarType(V)<>varDate) or (TVarData(V).VDate<>45351) then
    Halt(1);
end.
