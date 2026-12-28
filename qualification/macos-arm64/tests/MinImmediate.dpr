program MinImmediate;
{$mode Delphi}{$Q+}{$R-}
uses SysUtils;
function AddMin(X: LongInt): LongInt; noinline;
begin Result:=X+Low(LongInt);end;
function SubMin(X: LongInt): LongInt; noinline;
begin Result:=X-Low(LongInt);end;
function AddConst(X: LongInt): LongInt; noinline;
begin Result:=X+Low(LongInt)+1;end;
var R: LongInt;
begin
  If AddMin(0)<>Low(LongInt) then Halt(1);
  If SubMin(-1)<>High(LongInt) then Halt(2);
  If AddConst(1)<>Low(LongInt)+2 then Halt(3);
  try R:=AddMin(-1);WriteLn(R);Halt(4);except on EIntOverflow do ;end;
  try R:=SubMin(0);WriteLn(R);Halt(5);except on EIntOverflow do ;end;
  WriteLn('MIN_IMMEDIATE_PASS');
end.
