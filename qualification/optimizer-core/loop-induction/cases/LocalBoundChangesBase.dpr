program LocalBoundChangesBase;
{$mode delphi}{$Q-}{$R-}
function Run: Int64; noinline;
var A,B:array of Int64; I:Int64;
  function Stop: Int64; noinline;
  begin A:=B; Result:=1; end;
begin
  SetLength(A,2); SetLength(B,2);
  A[0]:=1; A[1]:=2; B[0]:=10; B[1]:=20;
  Result:=0;
  for I:=0 to Stop do Result:=Result+A[I];
end;
begin Writeln(Run); end.
