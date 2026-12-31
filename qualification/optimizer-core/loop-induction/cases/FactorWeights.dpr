program FactorWeights;
{$mode delphi}{$Q-}{$R+}
uses SysUtils;
type TWeights=array of Int64;
var W,B:TWeights;
    Seen,StartCalls,EndCalls,Value:Int64;
    Prefix:array[1..3] of Int64;
function Scalar(N,A,C:Int64):Int64; noinline;
var I:Int64;
begin
  Result:=0;
  for I:=1 to N do Result:=Result+I*A+I*C;
end;
function Many(N:Int64):Int64; noinline;
var I:Int64;
begin
  Result:=0;
  for I:=1 to N do Result:=Result+I*W[0]+I*W[1]+I*W[2]+I*W[3];
end;
function Hot(N:Int64):Int64; noinline;
var I:Int64;
begin
  Result:=0;
  for I:=1 to N do Result:=Result+I*W[0]+I*W[1];
end;
function Down(N:Int64):Int64; noinline;
var I:Int64;
begin
  Result:=0;
  for I:=N downto 1 do Result:=Result+I*W[0]+I*W[1];
end;
function Skip(N:Int64):Int64; noinline;
var I:Int64;
begin
  Result:=0;
  for I:=1 to N do begin
    if I=2 then Continue;
    Result:=Result+I*W[0]+I*W[1];
  end;
end;
function After(N:Int64):Int64; noinline;
var I:Int64;
begin
  Result:=0;
  for I:=1 to N do begin
    Result:=Result+I*W[0]+I*W[1];
    if I=2 then Continue;
  end;
end;
function Conditional(Take:Boolean):Int64; noinline;
var I:Int64;
begin
  Result:=0;
  for I:=1 to 3 do
    if Take then Result:=Result+I*W[0]+I*W[1];
end;
function Before:Int64; noinline;
var I:Int64;
begin
  Result:=0;
  for I:=1 to 3 do begin
    Seen:=1;
    Result:=Result+I*W[0]+I*W[1];
  end;
end;
function Mutate:Int64; noinline;
var I:Int64;
begin
  Result:=0;
  for I:=1 to 3 do begin
    B[0]:=I+2;
    Result:=Result+I*W[0]+I*W[1];
  end;
end;
function StartValue:Int64; noinline;
begin
  Inc(StartCalls);
  W[0]:=7;
  Result:=1;
end;
function EndValue:Int64; noinline;
begin
  Inc(EndCalls);
  W[0]:=11;
  Result:=3;
end;
function Bound:Int64; noinline;
var I:Int64;
begin
  Result:=0;
  for I:=StartValue to EndValue do Result:=Result+I*W[0]+I*W[1];
end;
function WithPrefix:Int64; noinline;
var I:Int64;
begin
  Result:=0;
  for I:=1 to 3 do begin
    Result:=Result+I*W[0]+I*W[1];
    Prefix[I]:=Result;
  end;
end;
{$Q+}
function Checked:Int64; noinline;
var I:Int64;
begin
  Result:=0;
  for I:=1 to 2 do Result:=Result+I*W[0]+I*W[1];
end;
{$Q-}
begin
  W:=nil;
  Writeln('empty ',Hot(-1),' ',Hot(0));
  try
    Value:=Hot(1);
    Writeln('empty-one ',Value);
  except
    on E:Exception do Writeln('empty-one ',E.ClassName);
  end;
  Writeln('conditional-false ',Conditional(False));
  try
    Value:=Conditional(True);
    Writeln('conditional-true ',Value);
  except
    on E:Exception do Writeln('conditional-true ',E.ClassName);
  end;
  Seen:=0;
  try
    Value:=Before;
    Writeln('before ',Value);
  except
    on E:Exception do Writeln('before ',E.ClassName,'/',Seen);
  end;
  SetLength(W,1);
  W[0]:=3;
  try
    Value:=Hot(1);
    Writeln('short ',Value);
  except
    on E:Exception do Writeln('short ',E.ClassName);
  end;
  SetLength(W,2);
  W[0]:=3;
  W[1]:=5;
  Writeln('good ',Hot(1),' ',Hot(3),' ',Down(3),' ',Skip(3),' ',After(3));
  Writeln('prefix ',WithPrefix,' ',Prefix[1],' ',Prefix[2],' ',Prefix[3]);
  B:=W;
  Writeln('alias ',Mutate,' ',W[0]);
  B:=nil;
  W[0]:=3;
  StartCalls:=0;
  EndCalls:=0;
  Writeln('bound ',Bound,' ',W[0],' ',StartCalls,' ',EndCalls);
  Writeln('scalar ',Scalar(3,3,5));
  SetLength(W,4);
  W[0]:=3;
  W[1]:=5;
  W[2]:=7;
  W[3]:=9;
  Writeln('many ',Many(3));
  W[0]:=High(Int64);
  W[1]:=-High(Int64);
  try
    Value:=Checked;
    Writeln('checked ',Value);
  except
    on E:Exception do Writeln('checked ',E.ClassName);
  end;
end.
