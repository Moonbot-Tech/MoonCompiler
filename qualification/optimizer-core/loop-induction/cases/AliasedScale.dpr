program AliasedScale;
{$mode delphi}{$Q-}{$R-}
var A,B: array of Int64;
function Sum: Int64; noinline;
var I: Int64;
begin
  Result:=0;
  for I:=1 to 3 do begin
    B[0]:=5;
    Result:=Result+I*A[0];
  end;
end;
begin
  SetLength(A,1);
  SetLength(B,1);
  A[0]:=3;
  Writeln('distinct ',Sum,' ',A[0]);
  A[0]:=3;
  B:=A;
  Writeln('shared ',Sum,' ',A[0]);
end.
