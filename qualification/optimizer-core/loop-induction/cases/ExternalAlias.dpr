program ExternalAlias;
{$mode objfpc}{$Q-}{$R-}
var Counter:Int64;
    I:Int64; external name 'U_$P$EXTERNALALIAS_$$_COUNTER';
    First:Int64; external name 'U_$P$EXTERNALALIAS_$$_COUNTER';
    Scale:array of Int64;
function Sum(N:Int64):Int64; noinline;
begin
  Result:=0;
  for I:=First to N do Result:=Result+I*Scale[0];
end;
function ExternalCounter(N:Int64):Int64; noinline;
begin
  Result:=0;
  for I:=Counter to N do Result:=Result+I*Scale[0];
end;
function ExternalStart(N:Int64):Int64; noinline;
begin
  Result:=0;
  for Counter:=First to N do Result:=Result+Counter*Scale[0];
end;
begin
  SetLength(Scale,1);Scale[0]:=3;Counter:=1;
  Writeln('both ',Sum(3));
  Counter:=1; Writeln('counter ',ExternalCounter(3));
  Counter:=1; Writeln('start ',ExternalStart(3));
end.
