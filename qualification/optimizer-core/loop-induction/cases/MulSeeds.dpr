program MulSeeds;
{$ifdef FPC}{$mode delphi}{$endif}{$APPTYPE CONSOLE}{$INLINE OFF}{$Q-}{$R-}
var Calls, N: Int64;
function Start: Int64; {$ifdef FPC}noinline;{$endif}
begin Inc(Calls); Result := Calls; end;
function Run: Int64; {$ifdef FPC}noinline;{$endif}
var I: Int64;
begin
  Result := 0;
  for I := Start to 3 do Result := Result + I*3 + I*5;
end;
begin Calls := 0; N := Run; Writeln(N,'/',Calls); end.
