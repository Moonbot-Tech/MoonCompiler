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
  SysUtils, Variants, Math, semordinaleval;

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
  If V <> 256 then Halt(20);
end;

function ChooseWide(X: Cardinal): Integer; overload;
begin
  Result := 1;
end;

function ChooseWide(X: UInt64): Integer; overload;
begin
  Result := 2;
end;

function ChooseSigned(X: Integer): Integer; overload;
begin
  Result := 1;
end;

function ChooseSigned(X: Cardinal): Integer; overload;
begin
  Result := 2;
end;

procedure CheckDestinations(A: Byte; K: Integer);
var
  V: Variant;
  Amount: Currency;
  Bits: Cardinal;
  Number: Integer;
begin
  Bits := A shl K;
  Number := A shl K;
  If (Bits <> $80000000) or (Number <> Low(Integer)) then Halt(32);
  V := A shl K;
  If (VarType(V) <> varLongWord) or (Int64(V) <> 2147483648) then Halt(33);
  Amount := A shl K;
  If Amount <> 2147483648 then Halt(34);
  If ChooseWide(A shl 1) <> 1 then Halt(35);
  If ChooseSigned(Ord(A <> 0) shl 0) <> 1 then Halt(50);
  If ChooseSigned(A shl 1) <> 1 then Halt(36);
  If ChooseSigned(Cardinal(A shl 1)) <> 2 then Halt(37);
end;

procedure CheckWidth(A: Byte; K, Limit: Integer; Base: UInt64; Flag: ByteBool);
var
  AsFloat: Double;
  Bits: Int64;
begin
  AsFloat := A shl K;
  Bits := A shl K;
  If (Bits <> 2147483648) or (AsFloat <> 2147483648.0) then Halt(9);
  If ((A shl K) < Base) or (Base > (A shl K)) then Halt(22);
  If Base + (A + 1) < Limit then Halt(10);
  If Base + (Ord(Flag) or 1) < Limit then Halt(11);
end;

{$R-}{$Q-}
procedure CheckIdentity(A, Divisor: Byte; W: Word; K: Integer);
var
  V: Int64;
begin
  V := (A shl K) div 1;
  If (V <> 2147483648) or ((A shl K) div 1 <= 0) then Halt(38);
  If V <> Int64((A shl K) div Divisor) then Halt(39);
  If Int64(W * W div 1) <> 4294836225 then Halt(40);
  If Int64(W * W + Integer(0)) <> -131071 then Halt(48);
  { DCC64 can reuse a previous zero extension at O+. The typed divisor
    selects a signed expression regardless of neighboring calculations. }
  {$IFDEF MOONCOMPILER_FULLVERSION}
  If Int64(W * W div Integer(1)) <> -131071 then Halt(49);
  {$ELSE}
    {$IFOPT O+}
  If Int64(W * W div Integer(1)) <> 4294836225 then Halt(49);
    {$ELSE}
  If Int64(W * W div Integer(1)) <> -131071 then Halt(49);
    {$ENDIF}
  {$ENDIF}
  If Int64((A shl K) div Integer(1)) <> Low(Integer) then Halt(41);
end;

procedure CheckPromotion(Flag: ByteBool; Mask: Word; U: UInt64; I: Integer);
begin
  If (Ord(Flag) and Mask) <> 256 then Halt(23);
  If (Ord(Flag) and 256) <> 256 then Halt(24);
  If Int64(not Ord(Flag) xor -1) <> -1 then Halt(25);
  { The five-bit sample in Mega handoffs is unsigned until explicitly centered. }
  If ((U + I) and 31) - 16 <> High(UInt64) - 14 then Halt(26);
  If (Integer((U + I) and 31) - 16) / 8 <> -1.875 then Halt(27);
end;

procedure CheckBooleanWidth(F: ByteBool; W: WordBool; B: Boolean; A: Byte; N: Word; S: ShortInt);
var
  V: Int64;
  Text: string;
begin
  If (Ord(F) <> A) or (N <> Ord(F)) or (Ord(W) <> N) then Halt(42);
  If (Ord(F) or A) <> Ord(F) then Halt(43);
  If (Ord(F) and not S <> -2) or (Ord(W) and not Ord(B) <> -2) then Halt(44);
  If (SizeOf((Ord(F) and not S)) <> 2) or (SizeOf((Ord(W) and not S)) <> 4) then Halt(45);
  V := (not (A + N)) + Integer(0);
  If V <> -65791 then Halt(46);
  Str(Ord(F), Text);
  If Text <> '-1' then Halt(47);
end;

procedure CheckRemainder(P: Cardinal; B: Boolean; Divisor: Integer);
var
  V: Int64;
begin
  V := P or not Ord(B);
  If V <> -1 - Ord(B) then Halt(28);
  If ((P or not Ord(B)) div 256 <> 0) or ((P or not Ord(B)) mod Divisor <> V) then Halt(29);
  If (P or not Ord(B)) and 255 <> 255 - Ord(B) then Halt(30);
  {$IFDEF MOONCOMPILER_FULLVERSION}
  If (P or not Ord(B)) mod 256 <> V then Halt(31);
  {$ELSE}
  { DCC64 uses the low byte only with the literal divisor. }
  If (P or not Ord(B)) mod 256 <> 255 - Ord(B) then Halt(31);
  {$ENDIF}
end;

procedure CheckFoldedMasks(F, G: ByteBool; U: UInt64);
var
  V: Variant;
begin
  If Int64(SignBit xor Ord(F)) <> -32769 then Halt(55);
  If Int64(not LowBit or Ord(G)) <> -2 then Halt(56);
  If Int64(Ord(F) xor PromotedBit) <> 4294934527 then Halt(57);
  If Int64(not (Ord(F) xor ShiftedBit)) <> 32768 then Halt(58);
  V := U + LowBit;
  If (VarType(V) <> varUInt64) or (V <> 4) then Halt(59);
  If Int64(Ord(F) xor (+LowBit)) <> -2 then Halt(60);
  If Int64(Ord(F) xor (1 shl 8)) <> 65279 then Halt(61);
  If Int64(not (+1) xor Ord(G)) <> 4294967294 then Halt(62);
  If Int64((not (+1)) xor Ord(G)) <> -2 then Halt(63);
  If Int64(not (+ShortInt(1)) and Ord(F)) <> -2 then Halt(64);
  If Int64(Pred((not (+1) xor Ord(G)) and Ord(G))) <> -1 then Halt(65);
end;

procedure CheckImportedMasks(F: ByteBool; U: UInt64; I: Integer);
var
  Value: Int64;
begin
  If Int64(Ord(F) and ClearLow) <> -2 then Halt(51);
  If Int64(Ord(F) and WideClearLow) <> 254 then Halt(52);
  If Int64(Ord(F) and UnsignedClearLow) <> 4294967294 then Halt(53);
  If CheckPrevious(U, I) <> High(Int64) then Halt(54);
  try
    Value := CheckPrevious(0, I);
    raise Exception.Create(IntToStr(Value));
  except
    on EIntOverflow do Exit;
  end;
end;

procedure CheckTickSource(T: TTick; Expected: UInt64);
var
  Source: TTickSource;
begin
  Source.Value := T;
  Calls := 0;
  If Min(High(Int64), Source.Direct) <> Expected then Halt(71);
  If Min(High(Int64), Source.Current) <> Expected then Halt(72);
  If Min(High(Int64), FetchTick(T)) <> Expected then Halt(73);
  If Calls <> 2 then Halt(74);
end;

procedure CheckOrdinalSource(N: NativeUInt);
const
  LocalOrdinal = Ord(High(NativeUInt));
begin
  If Min(Int64(1), N) <> 1 then Halt(75);
  If Max(Int64(1), High(NativeUInt)) <> High(UInt64) then Halt(76);
  If Min(Int64(1), Ord(N)) <> -1 then Halt(77);
  If Min(Int64(1), LocalOrdinal) <> -1 then Halt(78);
  If Min(Int64(1), StoredOrdinal) <> -1 then Halt(79);
  If Max(Int64(1), Ord(High(NativeUInt)) shr 0) <> 1 then Halt(80);
  If Max(Int64(1), not not Ord(High(NativeUInt))) <> 1 then Halt(81);
end;

begin
  CheckOrdinalSource(High(NativeUInt));
  CheckTickSource(High(TTick), High(Int64));
  CheckTickSource(41, 41);
  CheckFoldedMasks(True, False, 3);
  CheckImportedMasks(True, UInt64(1) shl 63, 0);
  CheckBooleanWidth(True, True, True, 255, 65535, 1);
  CheckDestinations(1, 31);
  CheckIdentity(1, 1, 65535, 31);
  CheckPromotion(True, 256, 1, 0);
  CheckRemainder(512, False, 256);
  CheckRemainder(512, True, 256);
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
  CheckWidth(1, 31, -1, 1, False);
  WriteLn('ORDINAL_EVALUATION_PASS');
end.
