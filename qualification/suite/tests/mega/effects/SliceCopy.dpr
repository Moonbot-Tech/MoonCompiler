program SliceCopy;
{$mode delphi}
uses SysUtils;
var CallsL, CallsH, Errors: Integer;
    A: array[0..5] of Integer;
    B: array of Integer;
    S: array[0..4] of string;
function Lo: Integer; noinline;
begin
  Inc(CallsL);
  Result := 1;
end;
function Hi: Integer; noinline;
begin
  Inc(CallsH);
  Result := 3;
end;
procedure Test(Value: array of Integer; var Alias: array of Integer); noinline;
begin
  If Length(Value) <> 3 then Halt(1);
  If (Value[0]<>2) or (Value[1]<>3) or (Value[2]<>4) then Inc(Errors);
  Alias[1] := 500;
  If Value[1]<>3 then Inc(Errors);
  Value[2] := -1;
  If Alias[2]<>4 then Inc(Errors);
  Alias[1] := 3;
end;
procedure Forward(var X: array of Integer);
begin
  Test(X[Lo..Hi],X[1..3]);
end;
procedure TestStrings(Value: array of string);
begin
  If (Length(Value) <> 3) or (Value[0]<>'2') or (Value[1]<>'3') or (Value[2]<>'4') then Halt(3);
  Value[1] := 'changed';
end;
procedure TestRaises(Value: array of Integer);
begin
  If Value[2]=4 then raise Exception.Create('x');
end;
var K,Index: Integer;
    P: PInteger;
function ChangeIndex: Integer; noinline;
begin
  Index:=2;
  Result:=3;
end;
procedure Slice(Value: array of Integer); noinline;
begin
  If (Length(Value)<>3) or (Value[0]<>2) or (Value[2]<>4) then Inc(Errors);
end;
begin
  SetLength(B, 6);
  for K:=0 to 5 do begin
    A[K]:=K+1;
    B[K]:=K+1;
  end;
  for K:=0 to 4 do S[K]:=IntToStr(K+1);
  Test(A[1..3],A[1..3]);
  Test(A[Lo..Hi],A[1..3]);
  Test(B[Lo..Hi],B[1..3]);
  Forward(A);
  Forward(B);
  TestStrings(S[Lo..Hi]);
  If S[2]<>'3' then Inc(Errors);
  for K:=1 to 3 do try
    TestRaises(A[Lo..Hi]);
    Inc(Errors);
  except
    on E:Exception do If E.Message<>'x' then Inc(Errors);
  end;
  Index:=0;
  Slice(A[AtomicIncrement(Index)..3]);
  If Index<>1 then Halt(4);
  P:=@Index;
  Slice(A[P^..ChangeIndex]);
  If Index<>2 then Halt(5);
  WriteLn('errors=',Errors,' low=',CallsL,' high=',CallsH);
  If (Errors<>0) or (CallsL<>8) or (CallsH<>8) then Halt(2);
end.
