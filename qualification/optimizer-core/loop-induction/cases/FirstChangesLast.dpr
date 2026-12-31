program FirstChangesLast;
{$ifdef FPC}{$mode delphi}{$endif}{$Q-}{$R-}
{$APPTYPE CONSOLE}
var Scale: array of Int64;
    Finish, Calls: Int64;
{$INLINE OFF}
function Begin1: Int64; {$ifdef FPC}noinline;{$endif}
begin
  Inc(Calls);
  Finish := 3;
  Result := 1;
end;
function Run: Int64; {$ifdef FPC}noinline;{$endif}
var I: Int64;
begin
  Result := 0;
  for I := Begin1 to Finish do
    Result := Result + I * Scale[0];
end;
procedure Check(F: Int64);
var N: Int64;
begin
  Finish := F;
  Calls := 0;
  N := Run;
  Writeln(F, '=', N, '/', Calls);
end;
begin
  SetLength(Scale, 1);
  Scale[0] := 3;
  Check(0);
  Check(1);
  Check(3);
  Check(5);
end.
