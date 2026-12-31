program AliasStart;
{$mode delphi}{$Q-}{$R-}
var I,FirstGlobal:Int64; Scale:array of Int64;
function Sum(var First:Int64;N:Int64):Int64; noinline;
begin
  Result:=0;
  for I:=First to N do Result:=Result+I*Scale[0];
end;
function Direct(N:Int64):Int64; noinline;
begin
  Result:=0;
  for I:=FirstGlobal to N do Result:=Result+I*Scale[0];
end;
begin
  SetLength(Scale,1);Scale[0]:=3;
  I:=1;
  Writeln('alias ',Sum(I,3));
  FirstGlobal:=1;
  Writeln('direct ',Direct(3));
end.
