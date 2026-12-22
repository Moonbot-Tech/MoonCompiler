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

var
  Calls: Integer;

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
begin
  Check((Mask and not Ord(A >= 0)) = 4094, 'constant comparison');
  Calls := 0;
  Check((not Ord(ReadFlag(B)) and Mask) = Mask - Ord(B), 'inverted flag');
  Check(Calls = 1, 'flag evaluation');
  Check(ByteKind(Ord(ReadFlag(B))) = 1, 'signed ordinal overload');
  Check(Calls = 2, 'argument evaluation');
  Check(ByteKind(Byte(Ord(B))) = 2, 'explicit ordinal overload');
  Check(UnsignedArg(Ord(B)) = Ord(B), 'unsigned overloads');
  V := not Ord(B);
  Check(V = -1 - Ord(B), 'signed assignment');
  Check(Int64(not Ord(B)) = V, 'signed widening');
  Check(((not Ord(B)) < 0) and (0 > (not Ord(B))), 'comparison against zero');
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
  Check(Raised, 'unsigned subtraction');
  Check(Int64(not not (Integer(0) shl K) or U) = -1, 'signed zero');
  Check(SizeOf(not (I mod (-1))) = 4, 'mod width');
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

begin
  Flags(5, True, 4095, 0);
  Flags(5, False, 4095, High(UInt64));
  Zeros(High(Integer), 4, High(UInt64), 1);
  Quotients(UInt64($8000000000000003), -2);
  Check(UncheckedProduct(UInt64($C000000000000001), -2) = 4611686018427387905, 'unchecked product');
  WriteLn('ORDINAL_CONSUMERS_PASS');
end.
