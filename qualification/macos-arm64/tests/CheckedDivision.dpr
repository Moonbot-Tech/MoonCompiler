program CheckedDivision;
{$mode delphi}{$Q+}{$R+}
uses SysUtils;
var Failures: Integer;
procedure Test32(X, Y: LongInt); noinline;
var R: LongInt;
begin
  try
    R := X div Y;
    WriteLn('s32 ',X,' div ',Y,' = ',R);
    If ((X=Low(LongInt)) and (Y=-1)) or (Y=0) then Inc(Failures);
  except
    on E: EIntOverflow do If (X<>Low(LongInt)) or (Y<>-1) then Inc(Failures);
    on E: EDivByZero do If Y<>0 then Inc(Failures);
  end;
  try
    R := X div -1;
    If X=Low(LongInt) then Inc(Failures) else If R<>-X then Inc(Failures);
  except
    on E: EIntOverflow do If X<>Low(LongInt) then Inc(Failures);
  end;
end;
procedure Test64(X, Y: Int64); noinline;
var R: Int64;
begin
  try
    R := X div Y;
    WriteLn('s64 ',X,' div ',Y,' = ',R);
    If ((X=Low(Int64)) and (Y=-1)) or (Y=0) then Inc(Failures);
  except
    on E: EIntOverflow do If (X<>Low(Int64)) or (Y<>-1) then Inc(Failures);
    on E: EDivByZero do If Y<>0 then Inc(Failures);
  end;
  try
    R := X div -1;
    If X=Low(Int64) then Inc(Failures) else If R<>-X then Inc(Failures);
  except
    on E: EIntOverflow do If X<>Low(Int64) then Inc(Failures);
  end;
end;
begin
  Test32(Low(LongInt),-1);
  Test32(Low(LongInt),1);
  Test32(0,-1);
  Test32(-2,-1);
  Test32(High(LongInt),0);
  Test64(Low(Int64),-1);
  Test64(Low(Int64),1);
  Test64(0,-1);
  Test64(-2,-1);
  Test64(High(Int64),0);
  WriteLn('failures=',Failures);
  If Failures<>0 then Halt(1);
end.
