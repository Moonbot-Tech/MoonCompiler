program mixed_integer_checks_semantic;

{$IFDEF FPC}
  {$mode delphi}
{$ELSE}
  {$APPTYPE CONSOLE}
{$ENDIF}

uses
  {$IFDEF FPC}
  mormot.core.fpcx64mm,
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  {$ENDIF}
  SysUtils;

{$INLINE OFF}
type
  TOperation = (opMultiply, opAdd, opSubtract, opOr, opXor);

{$R+}{$Q-}
procedure CheckRange(U: UInt64; I: Integer);
var
  Op: TOperation;
  V, Expected: Int64;
begin
  for Op := Low(TOperation) to High(TOperation) do begin
    Expected := Int64(U);
    If Op = opMultiply then Expected := 0;
    case Op of
      opMultiply: V := U * I;
      opAdd: V := Int64(U + I);
      opSubtract: V := Int64(U - I);
      opOr: V := Int64(U or I);
      opXor: V := Int64(U xor I);
    end;
    If V <> Expected then Halt(2);
  end;
end;

{$R-}{$Q-}
procedure CheckSign(U: UInt64; V: Int64; ExpectedBits: UInt64);
begin
  If UInt64(U + V) <> ExpectedBits then Halt(5);
  If (U + V) < 0 then Halt(11);
end;

{$R-}{$Q+}
procedure CheckOverflow(U: UInt64; I: Integer);
var
  V: Int64;
begin
  try
    V := U * I;
  except
    on EIntOverflow do exit;
  end;
  raise Exception.Create('unchecked product ' + IntToStr(V));
end;

{$R+}{$Q+}
procedure CheckProducts(U: UInt64; B: Boolean);
var
  V: Int64;
begin
  If (U <> High(UInt64)) or B then Halt(12);
  V := Int64(U * ShortInt(Ord(B)));
  If V <> 0 then Halt(6);
  try
    V := Int64(U * (Ord(B) - 1));
    WriteLn('Unexpected product ', V);
    Halt(7);
  except
    on EIntOverflow do exit;
  end;
end;

function Limit(var Calls: Integer): Integer;
begin
  Inc(Calls);
  Result := 6;
end;

procedure CheckComparison(U: UInt64; I: Integer);
var
  Calls: Integer;
  Less, Raised: Boolean;
begin
  Calls := 0;
  Raised := False;
  try
    Less := UInt64(U + I) < Limit(Calls);
  except
    on EIntOverflow do Raised := True;
  end;
  If Calls <> 1 then Halt(8);
  If not Raised then raise Exception.Create('unchecked comparison ' + BoolToStr(Less, True));
end;

procedure CheckHighSum(U: UInt64; I: Integer);
var
  V: UInt64;
begin
  try
    V := UInt64(U + I);
  except
    on EIntOverflow do begin
      If (U = High(UInt64)) and (I = 2) then exit;
      raise;
    end;
  end;
  If (U <> High(Int64)) or (V <> UInt64($8000000000000000)) then Halt(10);
end;

function ReadUnsigned(U: UInt64): UInt64;
begin
  Result := U;
end;

function ReadSigned(I: Integer): Integer;
begin
  Result := I;
end;

function Fail(var Calls: Integer): Int64;
begin
  Inc(Calls);
  raise EArgumentException.Create('right operand');
end;

procedure CheckRightOperand(U: UInt64; I: Integer);
var
  Calls: Integer;
  Op: Integer;
  V: Int64;
begin
  { A change to mixed arithmetic must preserve the call and the exception
    that reaches the caller, including inside a larger expression. }
  for Op := 0 to 4 do begin
    Calls := 0;
    try
      case Op of
        0: V := Int64((ReadUnsigned(U) + ReadSigned(I)) or Fail(Calls));
        1: V := Ord((ReadUnsigned(U) + ReadSigned(I)) = Fail(Calls));
        2: V := Int64((ReadUnsigned(U) + ReadSigned(I)) div Fail(Calls));
        3: V := Int64((ReadUnsigned(U) + ReadSigned(I)) + Fail(Calls));
        4: V := Ord(UInt64(ReadUnsigned(U) + ReadSigned(I)) < Fail(Calls));
      end;
      raise Exception.Create('missing exception, value ' + IntToStr(V));
    except
      on EArgumentException do If Calls <> 1 then Halt(11);
    end;
  end;
end;

begin
  CheckRightOperand(5, -1);
  CheckRightOperand(5, 1);
  CheckRange(High(Int64), 0);
  CheckRange(UInt64(High(Int64)) + 1, 0);
  CheckRange(High(UInt64), 0);
  CheckSign(5, 1, 6);
  CheckSign(High(UInt64), -65535, $FFFFFFFFFFFF0000);
  CheckSign(UInt64($7FFFFFFFFFFFFF00), 2147483647, $800000007FFFFEFF);
  CheckSign(UInt64($7FFFFFFFFFFFFF00), 4294967295, $80000000FFFFFEFF);
  CheckOverflow(5, -1);
  CheckProducts(High(UInt64), False);
  CheckComparison(5, -1);
  CheckHighSum(High(Int64), 1);
  CheckHighSum(High(UInt64), 2);
  WriteLn('MIXED_INTEGER_CHECKS_PASS');
end.
