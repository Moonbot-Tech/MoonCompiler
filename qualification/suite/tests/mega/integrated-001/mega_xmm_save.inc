{ The return value can be correct even if a local overwrites the caller's
  saved XMM register. Keep all 128 bits live across the entire call. }
{$push}
{$asmmode intel}
type
  TXmmCall = function: Int64; ms_abi_default;
  TXmmState = array[6..15, 0..1] of UInt64;

procedure XmmWrite(var Slot: Int64); ms_abi_default; noinline;
begin
  Slot := $1122334455667788;
end;

function XmmFloat(I: Int64): Double; ms_abi_default; noinline;
begin
  Result := I;
end;

{ Inline asm forces a frame pointer. Keep the first Double alive across a
  second call in plain Pascal to exercise RSP-relative saves as well. }
function XmmNoAsm: Int64; ms_abi_default; noinline;
begin
  if XmmFloat(2) + XmmFloat(3) = 5 then
    Result := $1122334455667788
  else
    Result := 0;
end;

{ A SysV function can freely clobber what the integer-only wrapper owes
  its own caller. No prior operation in that wrapper mentions an XMM. }
function XmmSysV: Int64; sysv_abi_default; assembler; nostackframe;
asm
  pxor xmm6, xmm6
  pxor xmm15, xmm15
  mov rax, $1122334455667788
end;

function XmmBridge: Int64; ms_abi_default; noinline;
begin
  Result := XmmSysV;
end;

function XmmOne: Int64; ms_abi_default; noinline;
var
  X, Y: Int64;
begin
  asm
    pxor xmm6, xmm6
  end ['XMM6'];
  XmmWrite(X);
  XmmWrite(Y);
  Result := X;
end;

function XmmMany: Int64; ms_abi_default; noinline;
var
  A, B, C: Int64;
begin
  asm
    pxor xmm6, xmm6
    pxor xmm7, xmm7
    pxor xmm8, xmm8
    pxor xmm9, xmm9
    pxor xmm10, xmm10
    pxor xmm11, xmm11
    pxor xmm12, xmm12
    pxor xmm13, xmm13
    pxor xmm14, xmm14
    pxor xmm15, xmm15
  end ['XMM6', 'XMM7', 'XMM8', 'XMM9', 'XMM10', 'XMM11', 'XMM12', 'XMM13', 'XMM14', 'XMM15'];
  XmmWrite(A);
  XmmWrite(B);
  XmmWrite(C);
  Result := B;
end;

{$ifdef win64}
function XmmManaged: Int64; noinline;
type
  TItem = record
    Number: Int64;
    Text: UnicodeString;
    Scale: Double;
  end;
var
  Item: TItem;
begin
  asm
    pxor xmm6, xmm6
    pxor xmm15, xmm15
  end ['XMM6', 'XMM15'];
  XmmWrite(Item.Number);
  Item.Text := IntToStr(Item.Number);
  if Length(Item.Text) > 0 then
    Result := Item.Number
  else
    Result := 0;
end;

{$endif}

procedure XmmRaise; ms_abi_default; noinline;
var
  X: Int64;
begin
  asm
    pxor xmm6, xmm6
  end ['XMM6'];
  XmmWrite(X);
  raise EAbort.Create('unwind');
end;

procedure XmmInnerRaise; sysv_abi_default; noinline;
begin
  XmmSysV;
  raise EAbort.Create('noreturn');
end;

{$push}{$stackframes on}
procedure XmmNoReturn; ms_abi_default; noinline; noreturn;
var
  X: Int64;
begin
  XmmWrite(X);
  XmmInnerRaise;
end;
{$pop}

function XmmCatch: Int64; ms_abi_default; noinline;
begin
  Result := 0;
  try
    XmmRaise;
  except
    on EAbort do Result := $1122334455667788;
  end;
end;

function XmmCatchNoReturn: Int64; ms_abi_default; noinline;
begin
  Result := 0;
  try
    XmmNoReturn;
  except
    on EAbort do Result := $1122334455667788;
  end;
end;

function XmmCallAndCapture(Target: TXmmCall; var State: TXmmState): Int64; ms_abi_default; assembler; nostackframe;
asm
  { Independent caller. Preserve our own caller on the stack, outside
    the frame under test. 32 bytes of shadow space, 10 registers, State. }
  sub rsp, 200
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}.cfi_def_cfa_offset 208{$endif}
  {$ifdef win64}.seh_stackalloc 200{$endif}
  movdqa [rsp+32], xmm6
  {$ifdef win64}.seh_savexmm xmm6, 32{$endif}
  movdqa [rsp+48], xmm7
  {$ifdef win64}.seh_savexmm xmm7, 48{$endif}
  movdqa [rsp+64], xmm8
  {$ifdef win64}.seh_savexmm xmm8, 64{$endif}
  movdqa [rsp+80], xmm9
  {$ifdef win64}.seh_savexmm xmm9, 80{$endif}
  movdqa [rsp+96], xmm10
  {$ifdef win64}.seh_savexmm xmm10, 96{$endif}
  movdqa [rsp+112], xmm11
  {$ifdef win64}.seh_savexmm xmm11, 112{$endif}
  movdqa [rsp+128], xmm12
  {$ifdef win64}.seh_savexmm xmm12, 128{$endif}
  movdqa [rsp+144], xmm13
  {$ifdef win64}.seh_savexmm xmm13, 144{$endif}
  movdqa [rsp+160], xmm14
  {$ifdef win64}.seh_savexmm xmm14, 160{$endif}
  movdqa [rsp+176], xmm15
  {$ifdef win64}.seh_savexmm xmm15, 176{$endif}
  {$ifdef win64}.seh_endprologue{$endif}
  mov [rsp+192], rdx
  movdqu xmm6, [rdx+0]
  movdqu xmm7, [rdx+16]
  movdqu xmm8, [rdx+32]
  movdqu xmm9, [rdx+48]
  movdqu xmm10, [rdx+64]
  movdqu xmm11, [rdx+80]
  movdqu xmm12, [rdx+96]
  movdqu xmm13, [rdx+112]
  movdqu xmm14, [rdx+128]
  movdqu xmm15, [rdx+144]
  call rcx
  mov rdx, [rsp+192]
  movdqu [rdx+0], xmm6
  movdqu [rdx+16], xmm7
  movdqu [rdx+32], xmm8
  movdqu [rdx+48], xmm9
  movdqu [rdx+64], xmm10
  movdqu [rdx+80], xmm11
  movdqu [rdx+96], xmm12
  movdqu [rdx+112], xmm13
  movdqu [rdx+128], xmm14
  movdqu [rdx+144], xmm15
  movdqa xmm6, [rsp+32]
  movdqa xmm7, [rsp+48]
  movdqa xmm8, [rsp+64]
  movdqa xmm9, [rsp+80]
  movdqa xmm10, [rsp+96]
  movdqa xmm11, [rsp+112]
  movdqa xmm12, [rsp+128]
  movdqa xmm13, [rsp+144]
  movdqa xmm14, [rsp+160]
  movdqa xmm15, [rsp+176]
  add rsp, 200
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}.cfi_def_cfa_offset 8{$endif}
end;
{$pop}

{ ABI-only failures feed the existing failure list. They do not change
  the cross-compiler digest of portable forms. }
procedure RunXmmSaves;
var
  Expected: TXmmState;
  I: Integer;

  procedure Probe(Target: TXmmCall; const Name: AnsiString);
  var
    Actual: TXmmState;
    R: Integer;
  begin
    Actual := Expected;
    if XmmCallAndCapture(Target, Actual) <> $1122334455667788 then
      Check(False, Name + '-return');
    for R := 6 to 15 do
      if (Expected[R, 0] <> Actual[R, 0]) or (Expected[R, 1] <> Actual[R, 1]) then
        Check(False, Name + '-xmm' + AnsiString(IntToStr(R)));
  end;

begin
  for I := 6 to 15 do
  begin
    Expected[I, 0] := $1234567800000000 + I;
    Expected[I, 1] := $7654321000000000 + I;
  end;
  Probe(@XmmNoAsm, 'abi-no-asm');
  Probe(@XmmBridge, 'abi-cross');
  Probe(@XmmOne, 'abi-one');
  Probe(@XmmMany, 'abi-many');
  {$ifdef win64}
  Probe(@XmmManaged, 'abi-managed');
  {$endif}
  Probe(@XmmCatch, 'abi-unwind');
  Probe(@XmmCatchNoReturn, 'abi-noreturn');
end;
