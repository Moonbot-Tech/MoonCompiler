program ordinal_checked_consumers_semantic;

{$IFDEF FPC}
  {$mode delphi}
{$ELSE}
  {$APPTYPE CONSOLE}
{$ENDIF}
{$INLINE ON}{$R+}{$Q+}

uses
  {$IFDEF FPC}
  mormot.core.fpcx64mm,
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  {$ENDIF}
  SysUtils;

var
  Entries, Reads: Integer;

function Identity(X: Int64): Int64; inline;
begin
  Result := X;
end;

function Consume(X: Int64): Integer; inline;
begin
  Inc(Entries);
  Result := 7;
end;

function ReadWide(U: UInt64): UInt64;
begin
  Inc(Reads);
  Result := U;
end;

procedure CheckStored(B: Boolean);
var
  X: Integer;
  U: UInt64;
begin
  { Both the sign and the call matter. Restoring only the range check
    made a previously successful call fail on the old -256 or -255. }
  X := (not Ord(B)) xor -1;
  If X <> Ord(B) then Halt(1);
  U := UInt64(Int64(X));
  If (Identity(U) and 255) <> Ord(B) then Halt(2);
end;

function Sink(X: Byte): Integer; inline;
begin
  Inc(Entries);
  Result := 7;
end;

function NextByte(X: Integer): Byte; inline;
begin
  Inc(Entries);
  Result := X + 1;
end;

procedure CheckComplement(B: Boolean; Negative: Integer);
var
  T, X: Integer;
begin
  { Test both sides of a storage boundary. Repairing only the literal
    XOR or only the parameter check used to prevent entry into Sink. }
  Entries := 0;
  T := not Ord(B);
  X := T xor Negative;
  If (X <> Ord(B)) or (T <> -1 - Ord(B)) then Halt(14);
  If Sink(X) <> 7 then Halt(15);
  X := (not Ord(B)) xor Negative;
  If X <> Ord(B) then Halt(16);
  If Sink(X) <> 7 then Halt(17);
  If Entries <> 2 then Halt(18);
  If not B then begin
    If NextByte(T) <> 0 then Halt(19);
    If Entries <> 3 then Halt(20);
  end;
  If (Byte(not Ord(B)) xor Negative) <> Ord(B) - 256 then Halt(21);
end;

procedure CheckResult(X: Integer);
var
  V: Byte;
begin
  Entries := 0;
  try
    V := NextByte(X);
    raise Exception.Create('missing check ' + IntToStr(V));
  except
    on ERangeError do If Entries <> 1 then Halt(23);
  end;
end;

procedure CheckUnused(U: UInt64; D: Int64);
var
  V: Integer;
begin
  Entries := 0;
  try
    V := Consume(U);
    raise Exception.Create('missing check ' + IntToStr(V));
  except
    on ERangeError do If Entries <> 0 then Halt(4);
  end;
  Entries := 0;
  try
    V := Consume(D + 1);
    raise Exception.Create('missing check ' + IntToStr(V));
  except
    on EIntOverflow do If Entries <> 0 then Halt(6);
  end;
  Entries := 0;
  Reads := 0;
  try
    V := Consume(ReadWide(U));
    raise Exception.Create('unchecked argument ' + IntToStr(V));
  except
    on ERangeError do If (Reads <> 1) or (Entries <> 0) then Halt(13);
  end;
  If Consume(UInt64(42)) <> 7 then Halt(7);
  If Entries <> 1 then Halt(8);
end;

{$Q-}{$R+}
procedure CheckQuotient(U: UInt64; I: Integer);
var
  V: Int64;
begin
  { Removing the premature operand check must not turn an exception
    into a successful signed division of the wrong value. }
  V := Int64((U + I) div 2);
  If V <> High(Int64) then Halt(9);
  If (U + UInt64(I)) div 2 <> UInt64(High(Int64)) then Halt(10);
end;

{$Q-}{$R-}
procedure CheckDivision(X, D: Int64);
var
  Value: Int64;
begin
  try
    Value := X div D;
    raise Exception.Create('unexpected quotient ' + IntToStr(Value));
  except
    on EIntOverflow do If D <> -1 then Halt(11);
    on EDivByZero do If D <> 0 then begin
      {$IF Defined(MOONCOMPILER_FULLVERSION) and Defined(LINUX) and Defined(CPUX86_64)}
      If (X <> Low(Int64)) or (D <> -1) then Halt(12);
      WriteLn('KNOWN quotient overflow reported as division by zero');
      {$ELSE}
      raise;
      {$ENDIF}
    end;
  end;
end;

begin
  CheckStored(False);
  CheckStored(True);
  CheckComplement(False, -1);
  CheckComplement(True, -1);
  CheckResult(255);
  CheckUnused(High(UInt64), High(Int64));
  CheckQuotient(High(UInt64), 0);
  CheckDivision(Low(Int64), -1);
  CheckDivision(7, 0);
  WriteLn('ORDINAL_CHECKED_CONSUMERS_PASS');
end.
