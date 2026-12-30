program width_regressions;
{$mode delphi}{$Q-}{$R-}

var
  WidthNarrow: Cardinal = 7;

function SelectLowField(Value, Other: QWord; Wide: Boolean): QWord; noinline;
begin
  if not Wide then Value := PCardinal(@Other)^;
  Result := Value;
end;

function SelectSigned(Value: Int64; Narrow: Boolean): Int64; noinline;
begin
  if Narrow then Value := Cardinal(Value);
  Result := Value;
end;

function SelectOldValue(Value, Other: QWord; Wide: Boolean): QWord; noinline;
begin
  if Wide then Value := Other else Value := Cardinal(Value);
  Result := Value;
end;

function SharedConstant(A, B, C: QWord; Take: Boolean): QWord; noinline;
begin
  if Take then C := 39
  else
  begin
    C := PCardinal(@B)^;
    A := 39;
  end;
  Result := A + B + C;
end;

function TwoExtensions(Value: QWord; var SignedCopy: Int64; Take: Boolean): QWord; noinline;
begin
  if Take then
  begin
    Value := Cardinal(Value);
    SignedCopy := LongInt(Value);
  end;
  Result := Value;
end;

function SignExtendAfterBranch(Value: LongInt; Take: Boolean): Int64; noinline;
var
  Wide: Int64;
begin
  Wide := Int64(QWord(Cardinal(Value)));
  if Take then Wide := LongInt(Wide);
  Result := Wide;
end;

function ImplicitWideRead(Value: Int64; Take: Boolean; Divisor: Int64): Int64; noinline;
begin
  Result := Value;
  if Take then Result := WidthNarrow;
  Result := Result mod Divisor;
end;

function SelectWordConstant(Value: QWord; Take: Boolean): QWord; noinline;
begin
  if Take then
  begin
    Value := $98765432;
    Value := Word(Value);
  end;
  Result := Value;
end;

function SelectThree(A, B, C: QWord; Wide: Boolean): QWord; noinline;
begin
  if not Wide then
  begin
    A := Cardinal(A);
    B := Cardinal(B);
    C := Cardinal(C);
  end;
  Result := A xor B xor C;
end;

procedure Check(Condition: Boolean; Code: Integer);
begin
  if not Condition then Halt(Code);
end;

var
  SignedCopy: Int64;

begin
  Check(SelectLowField($100000007, $280000001, True) = $100000007, 1);
  Check(SelectLowField($100000007, $280000001, False) = $80000001, 2);
  Check(SelectSigned(-1, False) = -1, 3);
  Check(SelectSigned(-1, True) = Int64($FFFFFFFF), 4);
  Check(SelectOldValue($100000007, $200000009, False) = 7, 5);
  Check(SelectOldValue($100000007, $200000009, True) = $200000009, 6);
  Check(SharedConstant(1, 2, 3, True) = 42, 7);
  Check(SharedConstant(1, 2, 3, False) = 43, 8);
  SignedCopy := 17;
  Check(TwoExtensions($1FFFFFFFF, SignedCopy, False) = $1FFFFFFFF, 9);
  Check(SignedCopy = 17, 10);
  Check(TwoExtensions($1FFFFFFFF, SignedCopy, True) = QWord($FFFFFFFF), 11);
  Check(SignedCopy = -1, 12);
  Check(SignExtendAfterBranch(-1, False) = 4294967295, 13);
  Check(SignExtendAfterBranch(-1, True) = -1, 14);
  Check(ImplicitWideRead(Int64(1) shl 40, False, 7) = 2, 15);
  Check(ImplicitWideRead(Int64(1) shl 40, True, 7) = 0, 16);
  Check(SelectWordConstant($1FFFFFFFF, False) = $1FFFFFFFF, 17);
  Check(SelectWordConstant($1FFFFFFFF, True) = $5432, 18);
  Check(SelectThree($100000001, $200000002, $400000004, True) = $700000007, 19);
  Check(SelectThree($100000001, $200000002, $400000004, False) = 7, 20);
  Writeln('WIDTH_REGRESSIONS_PASS');
end.
