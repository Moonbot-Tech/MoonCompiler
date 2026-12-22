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

begin
  CheckBorrow(0);
  CheckBorrow(1);
  CheckBorrow(High(Cardinal));
  Check(-1, 3, High(UInt64), High(UInt64));
  Check(-1, Low(Integer), High(UInt64), 1);
  Check(1, 0, 0, 0);
  WriteLn('CHECKED_LATE_CONSTANTS_PASS');
end.
