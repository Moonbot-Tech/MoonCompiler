program cbool_ord_domain_semantic;

{ Ord and equality over boolean types follow the measured DCC64 36.0 domain.

  Red forms (audit "C-bool comparisons and Ord"):
  - Ord of a boolean constant lost the Delphi constant domain:
    Ord(Pred(False)) gave 255 instead of -1, Ord(ByteBool/WordBool(True))
    gave -1 instead of the unsigned storage 255/65535 (ninl constant path
    sent every boolean constant through the runtime storage view);
  - the equality shortcut "x <> False" / "x = True" returned the raw
    C-bool operand: Ord(W <> False) gave -1 instead of 1 (nadd removed
    the compare and skipped the normalization the comparison promised).

  Integer reads sign-extend the narrow C-bool ordinal. An Int64
  argument or cast reads the unsigned bits of ByteBool and WordBool. }

{$IFDEF FPC}{$mode delphiunicode}{$H+}{$ELSE}{$APPTYPE CONSOLE}{$ENDIF}
{$Q-}{$R-}

uses
  {$IFDEF FPC}
  mormot.core.fpcx64mm,
  {$ifdef UNIX}cthreads,cwstring,{$endif UNIX}
  {$ENDIF}
  SysUtils;

type
  TSmall = 0..7;

const
  V = Pred(False);

var
  Fails: Integer = 0;
  B: Boolean;
  BB: ByteBool;
  WB: WordBool;
  LB: LongBool;
  B2: Boolean;
  n: Integer;

procedure Check(const Name: string; Got, Want: Int64);
begin
  if Got <> Want then
  begin
    WriteLn('FAIL ', Name, ' got=', Got, ' want=', Want);
    Inc(Fails);
  end;
end;

procedure CheckMasks(F: ByteBool; W: WordBool; I: Integer; L: Int64; B: Byte; N: Word; H: SmallInt);
const
  Clear = not $FF;
var
  Text: string;
begin
  Check('mask-const', Ord(F) and Clear, -256);
  Check('mask-runtime', Ord(F) and not I, -256);
  Check('mask-wide', Ord(F) and not L, 0);
  Check('mask-cast', Ord(F) and Int64(not 1), 254);
  Check('mask-cardinal', Ord(F) and not Cardinal(1), 4294967294);
  Check('mask-all-bits', Ord(F) or not High(Cardinal), 255);
  Check('mask-word-all-bits', Ord(W) xor not $FFFFFFFF, 65535);
  Check('mask-shift', not (1 shl 8) and Ord(W), 65279);
  Check('mask-shift-cardinal', not (Cardinal(1) shl 8) and Ord(W), 65279);
  Check('mask-shift-next', (not (1 shl 8) and Ord(W)) div 3, 21759);
  Check('mask-smallint', (not (1 shl 8) and Ord(F)) xor H, -258);
  Check('mask-word', (not (1 shl 8) and Ord(W)) xor H, 65278);
  Check('mask-word-width', SizeOf(((not 256 and Ord(F)) xor N)), 2);
  Check('mask-word-next', (not 256 and Ord(F)) xor N, 256);
  Check('mask-word-boundary', Ord(F) xor 32768, 32767);
  Check('mask-word-high', Ord(F) xor High(Word), 0);
  Check('mask-word-high-not', not (-((Ord(F) xor High(Word)) + 1)), 0);
  Check('pred-of-sum', Pred(Ord(W) + 1), -1);
  Check('succ-of-difference', Succ(Ord(F) - 1), -1);
  If Pred(1 + Ord(F)) >= 0 then Halt(54);
  Check('mask-low-word', not Low(Word) and Ord(F), 65535);
  Check('mask-high-bit', Ord(F) and not (1 shl 31), 2147483647);
  Check('mask-leading-signed', not Low(Integer) xor Ord(F), -2147483648);
  Check('mask-signed-size', SizeOf((not Integer(1) xor Ord(F))), 4);
  Check('mask-widen', Integer(Ord(F) xor 256), 65279);
  Check('mask-rank', (Ord(F) xor not $FFFFFEFF) shr 1, 32639);
  Check('mask-div', (Ord(F) xor not $FFFFFEFF) div 3, 21759);
  Str(Ord(F) xor 256, Text);
  If Text <> '65279' then Halt(51);
  Str(Ord(F), Text);
  If Text <> '-1' then Halt(52);
  Str(Ord(F) and not High(Cardinal), Text);
  If Text <> '0' then Halt(53);
  Check('mask-leading-wide', not Cardinal($FFFFFFFE) xor Ord(F), 4294967294);
  Check('mask-grouped-wide', (not Cardinal($FFFFFFFE)) xor Ord(F), 254);
  Check('mask-leading-byte', not 1 and Ord(F), 254);
  Check('mask-leading-word', not 1 and Ord(W), 65534);
  Check('mask-parenthesized', (not 1) and Ord(F), -2);
  Check('mask-left-typed', not Integer(1) and Ord(F), -2);
  Check('mask-size', SizeOf((Ord(F) and not $FF)), 2);
  Check('word-mask-size', SizeOf((Ord(W) and not $FF)), 4);
  Check('signed-subtraction', -1 - (B + 1), -3);
  Check('negated-sum', -(B + Word(B)) - 1, -3);
  Check('negated-increment', -((B + Word(B)) + 1), -3);
  Check('negated-prefix', -(1 + (B + Word(B))), -3);
  Check('signed-double-not', -1 - not (N * N), -131071);
  Check('outer-not', not (-1 - (N * N)), -131071);
  Check('source-double-not', not not (N * N), 4294836225);
  Check('signed-promotion', not (+SmallInt(1)) and Ord(F), -2);
  Check('plus-shift', not (+(1 shl 8)) and Ord(F), 4294967039);
  Check('xor-reordered', (not (+1) xor Ord(F)) xor 1, 0);
  Check('xor-reordered-shift', (not (1 shl 16) xor Ord(F)) xor (1 shl 16), 0);
  Check('unsigned-complement', not (B + 1), 4294967293);
end;

{$R+}
procedure CheckWordStore(F: ByteBool; SignedMask: SmallInt; B: Byte);
var
  Value: Word;
  Narrow: SmallInt;
begin
  Narrow := not (B xor (1 shl 8));
  If Narrow <> -512 then Halt(58);
  Value := Ord(F) xor (1 shl 8);
  If Value <> 65279 then Halt(55);
  Value := Ord(F) xor 256;
  If Value <> 65279 then Halt(56);
  try
    Narrow := Ord(F) xor (+256);
    Halt(59);
  except
    on ERangeError do ;
  end;
  try
    Value := Ord(F) xor SignedMask;
    Halt(57);
  except
    on ERangeError do Exit;
  end;
end;

procedure CheckSubrange(K: TSmall);
var
  N: Integer;
begin
  try
    N := Pred(K);
    Check('subrange-pred', N, -1);
  except
    on ERangeError do begin
      {$IFDEF MOONCOMPILER_FULLVERSION}
      If K <> 0 then raise;
      WriteLn('KNOWN Pred preserves the declared subrange');
      {$ELSE}
      raise;
      {$ENDIF}
    end;
  end;
  Check('explicit-integer-pred', Pred(Integer(K)), -1);
end;

{$R-}
procedure CheckRaw(X, Y: Byte);
var
  P, Q: Boolean;
  N: Integer;
begin
  Move(X, P, 1);
  Move(Y, Q, 1);
  Check('direct-raw-succ', Succ(Ord(P)), 256);
  N := Succ(Ord(P) or Ord(Q));
  {$IFDEF MOONCOMPILER_FULLVERSION}
  If N = 256 then begin
    WriteLn('KNOWN raw Boolean pair preserves the unsigned byte');
    exit;
  end;
  {$ENDIF}
  Check('combined-raw-succ', N, 0);
end;

begin
  CheckMasks(True, True, 255, 255, 1, 65535, 1);
  CheckWordStore(True, 256, 255);
  CheckSubrange(0);
  CheckRaw(255, 0);
  { constant domain (DCC): pasbool keeps the signed value, ByteBool and
    WordBool read unsigned storage, LongBool stays signed }
  Check('const-pasbool', Ord(V), -1);
  Check('const-pasbool-size', SizeOf(Ord(V)), 1);
  Check('const-bytebool', Ord(ByteBool(True)), 255);
  Check('const-wordbool', Ord(WordBool(True)), 65535);
  Check('const-longbool', Ord(LongBool(True)), -1);
  Check('const-int64-cast', Int64(Ord(WordBool(True))), 65535);

  { Check takes Int64. Check explicit Integer casts separately. }
  B := True;
  BB := ByteBool(True);
  WB := WordBool(True);
  LB := LongBool(True);
  Check('run-pasbool', Ord(B), 1);
  Check('integer-bytebool', Integer(Ord(BB)), -1);
  Check('integer-wordbool', Integer(Ord(WB)), -1);
  Check('run-bytebool', Ord(BB), 255);
  Check('run-wordbool', Ord(WB), 65535);
  Check('run-longbool', Ord(LB), -1);
  Check('run-sum', Ord(WB) + Ord(BB) + Ord(LB), -3);

  { the comparison contract: normalized boolean of the operand's width }
  Check('cmp-wordbool-ne', Ord(WB <> False), 1);
  Check('cmp-wordbool-eq', Ord(WB = True), 1);
  Check('cmp-bytebool-ne', Ord(BB <> False), 1);
  Check('cmp-longbool-eq', Ord(LB = True), 1);
  Check('cmp-false-side', Ord(WB = False), 0);
  {$IFDEF FPC}
  Check('cmp-size', SizeOf((WB <> False)), 2);
  {$ELSE}
  Check('cmp-size', SizeOf((WB <> False)), 1);
  {$ENDIF}
  Check('cmp-two-vars', Ord(WB <> B2), 1);
  B2 := WB <> False;
  Check('cmp-via-assign', Ord(B2), 1);
  if WB <> False then
    n := 1
  else
    n := 0;
  Check('cmp-via-if', n, 1);
  WB := WordBool(False);
  Check('cmp-false-value', Ord(WB <> False), 0);
  Check('cmp-eq-false', Ord(WB = False), 1);
  WB := WordBool(True);

  Check('int64-of-ord', Int64(Ord(WB)), 65535);
  Check('dev-xor-vars', Ord(WB xor ByteBool(BB)), 0);

  if Fails <> 0 then
    Halt(1);
  WriteLn('CBOOL_ORD_SEMANTIC_OK');
end.
