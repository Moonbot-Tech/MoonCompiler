program checked_late_constants_semantic;

{$IFDEF FPC}
  {$mode delphi}
{$ELSE}
  {$APPTYPE CONSOLE}
{$ENDIF}
{$INLINE OFF}
{$Q+}{$R-}

uses
  {$IFDEF FPC}
  mormot.core.fpcx64mm,
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  {$ENDIF}
  SysUtils;

var
  Calls: Integer;

function ReadValue(I: Integer): Integer;
begin
  Inc(Calls);
  Result := I;
end;

procedure Check(I, J: Integer; U, V: UInt64);
var
  X: Int64;
  Raised: Boolean;
begin
  { SHR by one can leave OF set. The remainder only becomes a constant
    after evaluation. MOV cannot supply flags for a checked multiply. }
  X := ((I shr 1) mod 1) * J;
  If X <> 0 then Halt(1);
  X := J + ((I shr 1) mod 1);
  If X <> J then Halt(2);
  X := J - ((I shr 1) mod 1);
  If X <> J then Halt(3);
  X := J * (((I shr 1) mod 1) + 1);
  If X <> J then Halt(4);

  Raised := False;
  try
    X := ((I shr 1) mod 1) - J;
    If X <> -Int64(J) then Halt(5);
  except
    on EIntOverflow do Raised := True;
  end;
  If Raised <> (J = Low(Integer)) then Halt(6);

  Raised := False;
  try
    X := Int64(((U shr 1) mod 1) - V);
    If X <> 0 then Halt(7);
  except
    on EIntOverflow do Raised := True;
  end;
  If Raised <> (V <> 0) then Halt(8);

  If V - ((U shr 1) mod 1) <> V then Halt(9);
  If V + ((U shr 1) mod 1) <> V then Halt(10);
  If ((U shr 1) mod 1) * V <> 0 then Halt(11);
  Calls := 0;
  X := ((ReadValue(I) shr 1) mod 1) * ReadValue(J);
  If (X <> 0) or (Calls <> 2) then Halt(12);
end;

procedure CheckBorrow(U: Cardinal);
var
  X: Int64;
  Raised: Boolean;
begin
  Raised := False;
  try
    X := (U mod 1) - U;
    If X <> 0 then Halt(13);
  except
    on EIntOverflow do Raised := True;
  end;
  If Raised <> (U <> 0) then Halt(14);
end;

{$R+}{$Q-}
type
  TBound = 10..20;

function TakeByte(X: Byte): Integer;
begin
  Inc(Calls);
  Result := X;
end;

function TakeBound(X: TBound): Integer;
begin
  Inc(Calls);
  Result := X;
end;

function TakeSigned(X: Integer): Integer;
begin
  Inc(Calls);
  Result := X;
end;

procedure CheckNarrow(I: Cardinal; Active: Boolean);
var
  V: Integer;
begin
  Calls := 0;
  try
    If Active then V := TakeByte((I mod 1) + 256) else V := 9;
    If Active or (V <> 9) then Halt(15);
  except
    on ERangeError do If not Active then raise;
  end;
  If Calls <> 0 then Halt(16);
  try
    V := TakeByte((ReadValue(Integer(I)) mod 1) + 256);
    Halt(17);
  except
    on ERangeError do If Calls <> 1 then Halt(18);
  end;
  try
    V := TakeBound(I mod 1);
    Halt(19);
  except
    on ERangeError do If Calls <> 1 then Halt(20);
  end;
  try
    V := TakeSigned(not (I mod 1));
    Halt(21);
  except
    on ERangeError do If Calls <> 1 then Halt(22);
  end;
  If TakeBound((I mod 1) + 20) <> 20 then Halt(23);
  If TakeByte(Byte((I mod 1) + 256)) <> 0 then Halt(24);
  If Calls <> 3 then Halt(25);
end;

{$R-}
procedure CheckUnchecked(I: Integer);
begin
  If TakeByte((I mod 1) + 256) <> 0 then Halt(26);
end;

begin
  CheckNarrow(5, False);
  CheckNarrow(9, True);
  CheckUnchecked(7);
  CheckBorrow(0);
  CheckBorrow(1);
  CheckBorrow(High(Cardinal));
  Check(-1, 3, High(UInt64), High(UInt64));
  Check(-1, Low(Integer), High(UInt64), 1);
  Check(1, 0, 0, 0);
  WriteLn('CHECKED_LATE_CONSTANTS_PASS');
end.
