program ordinal_consumers_semantic;

{$IFDEF FPC}
  {$mode delphi}
{$ELSE}
  {$APPTYPE CONSOLE}
{$ENDIF}
{$R+}{$Q+}

uses
  {$IFDEF FPC}
  mormot.core.fpcx64mm,
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  {$ENDIF}
  SysUtils;

type
  TChooser = class
    function Pick(X: ShortInt): string; overload;
    function Pick(X: Byte): string; overload;
  end;

var
  Calls: Integer;

function TChooser.Pick(X: ShortInt): string;
begin
  Result := 'signed' + IntToStr(X);
end;

function TChooser.Pick(X: Byte): string;
begin
  Result := 'byte' + IntToStr(X);
end;

procedure Check(OK: Boolean; const What: string);
begin
  If not OK then raise Exception.Create(What);
end;

function ReadIndex(I: Integer): Integer;
begin
  Inc(Calls);
  If I < 0 then raise ERangeError.Create('index');
  Result := I;
end;

function ReadFlag(B: Boolean): Boolean;
begin
  Inc(Calls);
  Result := B;
end;

function Kind(X: Int64): Integer; overload;
begin
  Result := 1;
end;

function Kind(X: UInt64): Integer; overload;
begin
  Result := 2;
end;

function SmallKind(X: ShortInt): Integer; overload;
begin
  Result := 1;
end;

function SmallKind(X: Byte): Integer; overload;
begin
  Result := 2;
end;

function ByteKind(X: ShortInt): Integer; overload;
begin
  Result := 1;
end;

function ByteKind(X: Byte): Integer; overload;
begin
  Result := 2;
end;

function ByteKind(X: Integer): Integer; overload;
begin
  Result := 3;
end;

function UnsignedArg(X: Byte): Integer; overload;
begin
  Result := X;
end;

function UnsignedArg(X: Word): Integer; overload;
begin
  { Keep the argument visible and distinguish the two overloads. }
  Result := 256 + X;
end;

function SignedArg(X: Byte): Integer; overload;
begin
  Result := 256 + X;
end;

function SignedArg(X: Integer): Integer; overload;
begin
  Result := X;
end;

function WideArg(X: Byte): Int64; overload;
begin
  Result := 256 + X;
end;

function WideArg(X: Int64): Int64; overload;
begin
  Result := X;
end;

function AsSigned(Value: Int64): Int64;
begin
  Result := Value;
end;

procedure Flags(A: Byte; B: Boolean; Mask: Integer; U: UInt64);
var
  V: Int64;
  Overflow: Boolean;
  Chooser: TChooser;
begin
  Check((Mask and not Ord(A >= 0)) = 4094, 'constant comparison');
  Calls := 0;
  Check((not Ord(ReadFlag(B)) and Mask) = Mask - Ord(B), 'inverted flag');
  Check(Calls = 1, 'flag evaluation');
  Check(ByteKind(Ord(ReadFlag(B))) = 1, 'signed ordinal overload');
  Check(Calls = 2, 'argument evaluation');
  Check(ByteKind(Byte(Ord(B))) = 2, 'explicit ordinal overload');
  { Folding a zero must preserve the type used to select the overload. }
  Check(SmallKind(Ord(B)) = 1, 'direct ordinal');
  Check(SmallKind(Ord(B) or 0) = 1, 'literal zero');
  Check(SmallKind(Ord(B) or Byte(0)) = 2, 'byte zero');
  Check(SmallKind(Byte(0) xor Ord(B)) = 2, 'reversed byte zero');
  Check(SmallKind(Ord(ReadFlag(B)) xor Low(Byte)) = 2, 'byte lower bound');
  Check(Calls = 3, 'folded ordinal argument evaluation');
  Check(ByteKind(Ord(B) or Byte(0)) = 3, 'mixed ordinal with Integer candidate');
  Check(ByteKind(A and Ord(B)) = 3, 'live Byte mask');
  Check(ByteKind(Byte(Ord(B) or A)) = 2, 'explicit Byte on mixed ordinal');
  Check(UnsignedArg(Ord(B)) = 256 + Ord(B), 'unsigned overloads');
  Check(UnsignedArg(Byte(Ord(B))) = Ord(B), 'explicit Byte overload');
  Check(UnsignedArg(Word(Ord(B))) = 256 + Ord(B), 'explicit Word overload');
  Chooser := TChooser.Create;
  try
    Check(Chooser.Pick(Ord(ReadFlag(B))) = 'signed' + IntToStr(Ord(B)), 'hidden receiver and result');
    Check(Calls = 4, 'method argument evaluation');
    Check(Chooser.Pick(Ord(B) xor Byte(0)) = 'byte' + IntToStr(Ord(B)), 'method with Byte operand');
  finally
    Chooser.Free;
  end;
  V := not Ord(B);
  Check(V = -1 - Ord(B), 'signed assignment');
  Check(Int64(not Ord(B)) = V, 'signed widening');
  Check(((not Ord(B)) < 0) = (V < 0), 'comparison against zero');
  Check((0 > (not Ord(B))) = (V < 0), 'reversed comparison against zero');
  Check(((not Ord(B)) shr 1) = 2147483647, 'shifted flag');
  Check((not Integer(Ord(B))) shr 1 = 2147483647, 'explicit Integer mask');
  Check(Int64(Word(A) * (not Ord(B))) = A * V, 'narrow product');
  Check(AsSigned(not Ord(B)) = V, 'signed argument');
  Check(Int64(not Byte(Ord(B))) = 255 - Ord(B), 'unsigned widening');
  Check((Mask and not Byte(Ord(B))) = 255 - Ord(B), 'explicit byte');
  Check((Mask and Byte(not Ord(B))) = 255 - Ord(B), 'explicit mask width');
  Check((Mask and not Ord(AnsiChar(A))) = 255 - A, 'character');
  If not B then begin
    V := Int64(U * Ord(B));
    Check(V = 0, 'high unsigned times false');
  end else begin
    Overflow := False;
    try
      V := Int64(U - (U or Ord(B)));
    except
      on EIntOverflow do Overflow := True;
    end;
    Check(Overflow, 'unsigned subtraction');
    Check(Kind(U * (Ord(B) - 1)) = 1, 'signed overload');
  end;
end;

{$R-}{$Q-}
procedure WordMask(W: Word; B: Boolean);
begin
  Check((Int64(not (W and not Ord(B)))) = -65536 + Ord(B), 'second Word complement');
  Check(Int64(not (Integer(W) and not Integer(Ord(B)))) = -65536 + Ord(B), 'explicit Word mask');
end;

procedure CheckOrdinalBytes;
var
  B: Boolean;
  X: Byte;
  Signed: Integer;
begin
  for X := 0 to 255 do begin
    Move(X, B, 1);
    Signed := X;
    If X >= 128 then Dec(Signed, 256);
    Check(UnsignedArg(Ord(B)) = 256 + X, 'unchecked Word ordinal');
    Check(SignedArg(Ord(B)) = X, 'unchecked Integer ordinal');
    Check(WideArg(Ord(B)) = Signed, 'Int64 ordinal');
    { Folding a bitwise identity must retain the signed expression type. }
    Check(SignedArg(Ord(B) or 0) = Signed, 'folded signed ordinal');
    Check(SignedArg(Ord(B) or Byte(0)) = X, 'folded unsigned ordinal');
    Check(UnsignedArg(Byte(Ord(B))) = X, 'explicit Byte ordinal');
  end;
end;

{$R+}{$Q+}
procedure CheckFlagProduct(Flags: Cardinal; ClearLow: Boolean);
var
  Stored: Cardinal;
  V: Int64;
begin
  { Preserve each individual value as well as the observable branch.
    Widening only the mask caused a new overflow in this comparison. }
  Check((Flags and not Ord(ClearLow)) = 513, 'Cardinal flag mask');
  Check((Flags and not Cardinal(Ord(ClearLow))) = 513, 'explicit Cardinal mask');
  Check(((Flags and not Ord(ClearLow)) * High(Integer)) > 0, 'flag product sign');
  Stored := Flags and not Ord(ClearLow);
  Check(Stored * High(Integer) > 0, 'stored flag product sign');
  V := Int64(Flags) * High(Integer);
  Check(V = 1101659110911, 'explicit wide product');
  Check(Int64(Flags * High(Integer)) = V, 'typed bound product');
end;

procedure CheckSignedByte(X: Byte);
var
  V: Integer;
begin
  { A checked Word argument must reject the same high bytes that
    a checked Integer argument accepts without sign extension. }
  Check(SignedArg(Ord(Boolean(X))) = X, 'checked Integer ordinal');
  try
    V := UnsignedArg(Ord(Boolean(X)));
    raise Exception.Create('unchecked Word argument ' + IntToStr(V));
  except
    on ERangeError do ;
  end;
  Check(UnsignedArg(Byte(Ord(Boolean(X)))) = X, 'explicit raw Byte');
end;

procedure CheckStoredMask(B: Boolean);
var
  U: Cardinal;
begin
  { Fixing the subtraction alone can introduce overflow for False.
    The earlier complement must preserve the sign through assignment. }
  U := Cardinal(not Ord(B)) xor High(Cardinal);
  Check(U = 0, 'complement stored before subtraction');
  Check(((Cardinal(0) - U) and 255) = 0, 'subtraction after stored mask');
  Check(((Cardinal(0) - (Cardinal(not Ord(B)) xor High(Cardinal))) and 255) = 0, 'direct masked subtraction');
end;

procedure Zeros(I, K: Integer; U: UInt64; W: Word);
var
  V: Int64;
  Raised: Boolean;
begin
  V := not (Cardinal(0) shr K);
  Check(V = High(Cardinal), 'zero shift');
  V := not not (Cardinal(0) shl K);
  Check(V = 0, 'second complement');
  Raised := False;
  try
    V := Int64(not not (Cardinal(0) shr K) - W);
  except
    on EIntOverflow do Raised := True;
  end;
  Check(Raised, 'subtraction after double complement');
  Check(Int64(not not (Integer(0) shl K) or U) = -1, 'signed zero');
  Check((SizeOf(not (I mod (-1)))) = 4, 'mod width');
  Check(SizeOf(not (I mod Int64(-1))) = 8, 'wide divisor');
  Check(Int64(U or (0 shl K)) = -1, 'ordinary shift');
  Check(Int64(U or (I mod (-1))) = -1, 'ordinary remainder');
  Calls := 0;
  V := not (Cardinal(0) shr ReadIndex(K));
  Check((V = High(Cardinal)) and (Calls = 1), 'shift evaluation');
  Raised := False;
  try
    V := not (ReadIndex(-K) mod (-1));
  except
    on ERangeError do Raised := True;
  end;
  Check(Raised and (Calls = 2), 'remainder evaluation');
  Raised := False;
  try
    V := not ((I + 1) mod (-1));
  except
    on EIntOverflow do Raised := True;
  end;
  Check(Raised, 'remainder overflow');
end;

procedure Quotients(U: UInt64; D: Int64);
var
  V: Int64;
  Raised: Boolean;
begin
  V := ((U div Int64(1)) or 1) div 2;
  Check(V = 4611686018427387905, 'unsigned quotient');
  Check(Kind(((U div Int64(1)) or 1) div 2) = 1, 'quotient overload');
  V := Int64((U div Int64(1)) or 1) div 2;
  Check(V = -4611686018427387902, 'explicit signed');
  V := (U div Int64(1)) or 1;
  Check(V div 2 = -4611686018427387902, 'stored signed');
  Raised := False;
  try
    V := ((U mod D) * 2) div 2;
  except
    on EIntOverflow do Raised := True;
  end;
  Check(Raised, 'checked product');
end;

{$Q-}{$R-}
function UncheckedProduct(U: UInt64; D: Int64): Int64;
begin
  Result := ((U mod D) * 2) div 2;
end;

procedure CheckMixed(U: UInt64; I: Integer; D: Int64);
var
  Q: Int64;
begin
  Check(Kind((U + I) and U) = 2, 'mixed and overload');
  Q := (U + I) div D;
  Check(Q = 0, 'unsigned division before comparison');
  Check(not (Q < D), 'zero is not below minus one');
  Check(not (D > ((U + I) div D)), 'reverse mixed comparison');
  { Delphi 12.2 reports 0 < -1 only for this operand order. Both
    directions in Moon must agree with the stored Int64 quotient. }
  {$IFDEF MOONCOMPILER_FULLVERSION}
  Check((((U + I) div D) < D) = (Q < D), 'direct mixed comparison');
  {$ELSE}
  Check(((U + I) div D) < D, 'Delphi direct comparison');
  {$ENDIF}
end;

procedure CheckDifference(U: UInt64; I: Integer; D, Expected: Int64);
var
  Q: Int64;
begin
  Q := (U - I) div D;
  Check(Q = Expected, 'difference quotient');
  Check((((U - I) div D) < D) = (Q < D), 'signed quotient');
  {$IFDEF MOONCOMPILER_FULLVERSION}
  Check((D > ((U - I) div D)) = (Q < D), 'reverse signed quotient');
  {$ENDIF}
end;

{$R+}
procedure CheckSignedArgument(U: UInt64; D: Int64);
var
  A: UInt64;
  V: Int64;
begin
  try
    V := AsSigned(UInt64(Int64(U + D)));
    raise Exception.Create('nested signed argument returned ' + IntToStr(V));
  except
    on ERangeError do ;
  end;
  { A correct sum still needs a range check at the signed parameter. }
  try
    A := UInt64(U + D);
    V := AsSigned(A);
    raise Exception.Create('stored signed argument returned ' + IntToStr(V));
  except
    on ERangeError do ;
  end;
end;

procedure CheckStoredDivision(U: UInt64; I: Integer; D: Int64);
var
  V: Int64;
begin
  V := Int64(U + I);
  Check(V = -2, 'stored mixed sum');
  Check((V div U) = 0, 'division after stored mixed sum');
  Check(not (D > (V div U)), 'reverse comparison after stored mixed sum');
  {$IFDEF MOONCOMPILER_FULLVERSION}
  Check(not ((V div U) < D), 'comparison after stored mixed sum');
  {$ELSE}
  Check((V div U) < D, 'Delphi comparison after stored mixed sum');
  {$ENDIF}
end;

{$Q+}
procedure CheckNestedOverflow(U: UInt64; I: Integer);
var
  V: Int64;
begin
  try
    V := Int64((I - U) - U);
    raise Exception.Create('nested difference returned ' + IntToStr(V));
  except
    on EIntOverflow do ;
  end;
end;

{$Q-}{$R-}
begin
  CheckNestedOverflow(High(Int64), 1);
  CheckMixed(5, -1, -1);
  CheckDifference(1, 3, 1, -2);
  CheckDifference(1, 3, 2, High(Int64));
  CheckSignedArgument(High(UInt64), 0);
  CheckStoredDivision(High(UInt64), -1, -1);
  Flags(5, True, 4095, 0);
  Flags(5, False, 4095, High(UInt64));
  WordMask(High(Word), False);
  WordMask(High(Word), True);
  CheckFlagProduct(513, False);
  CheckOrdinalBytes;
  CheckSignedByte(128);
  CheckSignedByte(255);
  CheckStoredMask(False);
  Zeros(High(Integer), 4, High(UInt64), 1);
  Quotients(UInt64($8000000000000003), -2);
  Check((UncheckedProduct(UInt64($C000000000000001), -2)) = 4611686018427387905, 'unchecked product');
  WriteLn('ORDINAL_CONSUMERS_PASS');
end.
