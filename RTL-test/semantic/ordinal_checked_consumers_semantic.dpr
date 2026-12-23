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
  If X <> Ord(B) then begin
    {$IFDEF MOONCOMPILER_FULLVERSION}
    If X <> Ord(B) - 256 then Halt(1);
    WriteLn('KNOWN narrow complement before call');
    {$ELSE}
    Halt(1);
    {$ENDIF}
  end;
  U := UInt64(Int64(X));
  If (Identity(U) and 255) <> Ord(B) then Halt(2);
end;

procedure CheckUnused(U: UInt64; D: Int64);
var
  V: Integer;
begin
  Entries := 0;
  try
    V := Consume(U);
    {$IFDEF MOONCOMPILER_FULLVERSION}
    If (Entries <> 1) or (V <> 7) then Halt(3);
    WriteLn('KNOWN unused parameter range');
    {$ELSE}
    Halt(3);
    {$ENDIF}
  except
    on ERangeError do If Entries <> 0 then Halt(4);
  end;
  Entries := 0;
  try
    V := Consume(D + 1);
    {$IFDEF MOONCOMPILER_FULLVERSION}
    If (Entries <> 1) or (V <> 7) then Halt(5);
    WriteLn('KNOWN unused parameter overflow');
    {$ELSE}
    Halt(5);
    {$ENDIF}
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
  try
    V := Int64((U + I) div 2);
    If V <> High(Int64) then Halt(9);
  except
    on ERangeError do begin
      {$IFDEF MOONCOMPILER_FULLVERSION}
      WriteLn('KNOWN operand rejected before division');
      {$ELSE}
      raise;
      {$ENDIF}
    end;
  end;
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
  CheckUnused(High(UInt64), High(Int64));
  CheckQuotient(High(UInt64), 0);
  CheckDivision(Low(Int64), -1);
  CheckDivision(7, 0);
  WriteLn('ORDINAL_CHECKED_CONSUMERS_PASS');
end.
