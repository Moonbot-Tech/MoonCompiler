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

procedure CheckSibling(U: UInt64; I: Integer; D: Int64);
var
  V: Int64;
begin
  { A new unsigned overflow check must not preempt the sibling call. }
  Calls := 0;
  try
    V := Int64((U - I) + Fail);
    raise Exception.Create(IntToStr(V));
  except
    on EArgumentException do If Calls <> 1 then Halt(12);
  end;
  Calls := 0;
  try
    V := Int64((U + D) + Fail);
    raise Exception.Create(IntToStr(V));
  except
    on EArgumentException do If Calls <> 1 then Halt(13);
  end;
end;

{$Q-}{$R-}
procedure CheckFlags(U: UInt64; B: Boolean; F: ByteBool; W: WordBool);
begin
  { Do not extend a signed Boolean ordinal as an unsigned subexpression. }
  If Integer(Ord(F)) <> -1 then Halt(14);
  If Cardinal(Ord(W)) <> High(Cardinal) then Halt(15);
  If Int64(U + Ord(F) * Ord(B)) <> 0 then Halt(16);
  If Int64(U + (Ord(F) xor Ord(B))) <> -1 then Halt(17);
  If Abs(U + (Ord(F) xor 128)) <> 128 then Halt(18);
end;

procedure CheckSubtotal(U: UInt64; A, B: Byte; Limit: Integer; Expected: Boolean);
begin
  { The positive subtotal must not turn 7 < -1 into an unsigned comparison. }
  If (U + (A + B + 1) < Limit) <> Expected then Halt(19);
end;

{$Q+}{$R+}
procedure CheckByteFlag(U: UInt64; F: ByteBool);
var
  V: Int64;
begin
  If Int64(U + (Byte(Ord(F)) or 1)) <> 256 then Halt(21);
  V := Int64(U + (Ord(F) or 1));
  If V = 256 then exit;
  {$IFDEF MOONCOMPILER_FULLVERSION}
  If V <> 0 then Halt(20);
  WriteLn('KNOWN signed ByteBool before unsigned sum');
  {$ELSE}
  Halt(20);
  {$ENDIF}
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
  CheckSibling(1, 3, -1);
  CheckFlags(1, True, True, True);
  CheckSubtotal(1, 2, 3, -1, False);
  CheckSubtotal(1, 2, 3, 8, True);
  CheckByteFlag(1, True);
  Cells[0] := 1;
  CheckCell(0, 1, 4, 4);
  CheckWidth(1, 31, -1, 0, False);
  WriteLn('ORDINAL_EVALUATION_PASS');
end.
