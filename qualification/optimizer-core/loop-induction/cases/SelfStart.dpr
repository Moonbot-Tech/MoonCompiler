program SelfStart;
{$mode delphi}{$Q-}{$R-}
var Scale:array of Int64;
function Sum(I,N:Int64):Int64; noinline;
begin
  Result:=0;
  for I:=I to N do Result:=Result+I*Scale[0];
end;
function PlusOne(I,N:Int64):Int64; noinline;
begin
  Result:=0;
  for I:=I+1 to N do Result:=Result+I*Scale[0];
end;
function PlusTwo(I,N:Int64):Int64; noinline;
begin
  Result:=0;
  for I:=I+2 to N do Result:=Result+I*Scale[0];
end;
begin
  SetLength(Scale,1);Scale[0]:=3;
  Writeln(Sum(1,3));
  Writeln(PlusOne(1,3));
  Writeln(PlusTwo(0,3));
end.
