program WideRemainder;
{$mode delphi}
function Check8(X: ShortInt): Int64; noinline;
begin
  Result:=Int64(X div 3)*3+(X mod 3);
end;
function Check16(X: SmallInt): Int64; noinline;
begin
  Result:=Int64(X div 7)*7+(X mod 7);
end;
function Check32(X: Integer): Int64; noinline;
begin
  Result:=Int64(X div 11)*11+(X mod 11);
end;
{$Q+}
function Checked(X: Integer): Int64; noinline;
begin
  Result:=Int64(X div 11)*11+(X mod 11);
end;
{$Q-}
var I:Integer;
begin
  for I:=-128 to 127 do If Check8(I)<>I then Halt(1);
  for I:=-32768 to 32767 do If Check16(I)<>I then Halt(2);
  for I:=-256 to 256 do If Check32(I)<>I then Halt(3);
  If (Check32(Low(Integer))<>Low(Integer)) or (Check32(High(Integer))<>High(Integer)) then Halt(4);
  If (Checked(Low(Integer))<>Low(Integer)) or (Checked(High(Integer))<>High(Integer)) then Halt(5);
  Writeln('DIV_MOD_WIDTH_PASS');
end.
