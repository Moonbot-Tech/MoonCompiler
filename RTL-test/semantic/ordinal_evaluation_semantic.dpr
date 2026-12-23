program ordinal_evaluation_semantic;

{$IFDEF FPC}
  {$mode delphi}
{$ELSE}
  {$APPTYPE CONSOLE}
{$ENDIF}
{$INLINE ON}{$Q+}{$R-}

uses
  {$IFDEF FPC}
  mormot.core.fpcx64mm,
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  {$ENDIF}
  SysUtils, semordinaleval;

var
  Cells: array[0..1] of UInt64;

function Next: Integer;
begin
  Inc(Calls);
  Result := Calls;
end;

procedure CheckEffects(U: UInt64; Delta, Limit: Integer);
var
  Less: Boolean;
begin
  Calls := 0;
  Less := UInt64(U + Delta) < (Next shl 1);
  If Less or (Calls <> 1) then Halt(1);

  Calls := 0;
  try
    Less := UInt64(U + (Fail shl 1)) < Limit;
    Halt(2);
  except
    on EArgumentException do If Calls <> 1 then Halt(3);
  end;
end;

{ A mask or a cast on the first operand must not suppress the next call. }
procedure CheckNested(U: UInt64; Delta: Integer);
var
  V: Int64;
begin
  Calls := 0;
  try
    V := Int64(((U + Delta) + Next) + Fail);
    raise Exception.Create(IntToStr(V));
  except
    on EArgumentException do If Calls <> 2 then Halt(4);
  end;
  Calls := 0;
  try
    V := Int64(((U + Delta) and 255) + Fail);
    raise Exception.Create(IntToStr(V));
  except
    on EArgumentException do If Calls <> 1 then Halt(5);
  end;
  Calls := 0;
  try
    V := Int64(Int64(U + Delta) + Fail);
    raise Exception.Create(IntToStr(V));
  except
    on EArgumentException do If Calls <> 1 then Halt(6);
  end;
end;

procedure CheckImported(U: UInt64; Delta: Integer);
var
  V: Int64;
begin
  { The runner hides the producer source before compiling this caller. }
  Calls := 0;
  try
    V := CheckedSum(U, Delta);
    raise Exception.Create(IntToStr(V));
  except
    on EArgumentException do If Calls <> 1 then Halt(7);
  end;
end;

{$R+}
procedure CheckCell(K, I, J: Integer; Charge: Cardinal);
var
  V: UInt64;
begin
  If Int64((Cells[K] + I) * (J + I)) <> 10 then Halt(8);
  try
    V := UInt64(Cells[K] + I) - (Charge + 1);
    raise Exception.Create(UIntToStr(V));
  except
    on EIntOverflow do ;
  end;
end;

procedure CheckWidth(A: Byte; K, Limit: Integer; Base: UInt64; Flag: ByteBool);
var
  AsFloat: Double;
  Bits: Int64;
begin
  AsFloat := A shl K;
  Bits := A shl K;
  If (Bits <> 2147483648) or (AsFloat <> 2147483648.0) then Halt(9);
  If Base + (A + 1) < Limit then Halt(10);
  If Base + (Ord(Flag) or 1) < Limit then Halt(11);
end;

begin
  CheckEffects(1, 1, -1);
  CheckNested(5, -1);
  CheckImported(5, -1);
  Cells[0] := 1;
  CheckCell(0, 1, 4, 4);
  CheckWidth(1, 31, -1, 0, False);
  WriteLn('ORDINAL_EVALUATION_PASS');
end.
