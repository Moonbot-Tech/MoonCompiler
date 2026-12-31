program BoundProduct;
{$ifdef FPC}{$mode delphi}{$endif}{$Q-}{$R-}
{$APPTYPE CONSOLE}
{$INLINE OFF}
function F(I,K:Int64):Int64; {$ifdef FPC}noinline;{$endif}
begin
  Result:=0;
  for I:=I*(K+1) to 6 do Result:=Result+I;
end;
begin
  Writeln(F(1,0));
end.
