program NestedBounds;
{$mode delphi}{$Q-}{$R-}
function Run: Int64; noinline;
var I,J: Int64;
begin
  Result:=0;
  for I:=1 to 3 do
    for J:=1 to I*3 do
      Result:=Result+I*3+J;
end;
begin Writeln(Run); end.
