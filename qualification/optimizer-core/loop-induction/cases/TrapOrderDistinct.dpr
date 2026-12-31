program TrapOrderDistinct;
{$mode delphi}{$Q-}{$R+}
uses SysUtils;
var A,B:array of Int64;
{ A[K+1] must fail before the checked index in B can overflow. }
function Score(N,K,J:Int64):Int64; noinline;
var I:Int64;
begin
  Result:=0;
  for I:=1 to N do Result:=Result+I*A[{$Q+} K+1 {$Q-}]+I*B[{$Q+} J+1 {$Q-}];
end;
var V:Int64;
begin
  A:=nil;
  B:=nil;
  try
    V:=Score(1,0,High(Int64));
    Writeln('first ',V);
  except
    on E:Exception do Writeln('first ',E.ClassName);
  end;
  SetLength(A,2);
  A[1]:=3;
  try
    V:=Score(1,0,High(Int64));
    Writeln('second ',V);
  except
    on E:Exception do Writeln('second ',E.ClassName);
  end;
end.
