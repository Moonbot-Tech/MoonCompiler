{ The return value can be correct even if a local overwrites the caller's
  saved XMM register. Keep all 128 bits live across the entire call. }
{$push}
{$asmmode intel}
type
  TXmmCall = function: Int64; ms_abi_default;
  TCallerState = record
    Vectors: array[6..15, 0..1] of UInt64;
    Integers: array[0..7] of UInt64;
  end;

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

{$push}{$stackframes on}
function GprOnly: Int64; ms_abi_default; noinline;
begin
  asm
    xor ebx, ebx
    xor esi, esi
    xor edi, edi
    xor r12, r12
    xor r13, r13
    xor r14, r14
    xor r15, r15
  end ['RBX', 'RSI', 'RDI', 'R12', 'R13', 'R14', 'R15'];
  Result := $1122334455667788;
end;

function MixedLarge: Int64; ms_abi_default; noinline;
var
  Slots: array[0..1023] of Int64;
begin
  asm
    xor ebx, ebx
    xor r12, r12
    xor r15, r15
    pxor xmm7, xmm7
    pxor xmm14, xmm14
  end ['RBX', 'R12', 'R15', 'XMM7', 'XMM14'];
  { Keep this a leaf so the Win64 stack probe can touch the future save area. }
  Slots[0] := $1122334455667788;
  Slots[High(Slots)] := $1122334455667788;
  Result := Slots[0] and Slots[High(Slots)];
end;
{$pop}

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

function XmmCallAndCapture(Target: TXmmCall; var State: TCallerState): Int64; ms_abi_default; assembler; nostackframe;
asm
  { Independent caller. Preserve our own caller on the stack, outside
    the frame under test. 32 bytes of shadow space, 10 vectors, 8 integers, State. }
  sub rsp, 264
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}.cfi_def_cfa_offset 272{$endif}
  {$ifdef win64}.seh_stackalloc 264{$endif}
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
  mov [rsp+192], rbx
  {$ifdef win64}.seh_savereg rbx, 192{$endif}
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}.cfi_offset rbx, -80{$endif}
  mov [rsp+200], rsi
  {$ifdef win64}.seh_savereg rsi, 200{$endif}
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}.cfi_offset rsi, -72{$endif}
  mov [rsp+208], rdi
  {$ifdef win64}.seh_savereg rdi, 208{$endif}
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}.cfi_offset rdi, -64{$endif}
  mov [rsp+216], r12
  {$ifdef win64}.seh_savereg r12, 216{$endif}
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}.cfi_offset r12, -56{$endif}
  mov [rsp+224], r13
  {$ifdef win64}.seh_savereg r13, 224{$endif}
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}.cfi_offset r13, -48{$endif}
  mov [rsp+232], r14
  {$ifdef win64}.seh_savereg r14, 232{$endif}
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}.cfi_offset r14, -40{$endif}
  mov [rsp+240], r15
  {$ifdef win64}.seh_savereg r15, 240{$endif}
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}.cfi_offset r15, -32{$endif}
  mov [rsp+248], rbp
  {$ifdef win64}.seh_savereg rbp, 248{$endif}
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}.cfi_offset rbp, -24{$endif}
  {$ifdef win64}.seh_endprologue{$endif}
  mov [rsp+256], rdx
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
  mov rbx, [rdx+160]
  mov rsi, [rdx+168]
  mov rdi, [rdx+176]
  mov r12, [rdx+184]
  mov r13, [rdx+192]
  mov r14, [rdx+200]
  mov r15, [rdx+208]
  mov rbp, [rdx+216]
  call rcx
  mov rdx, [rsp+256]
  mov [rdx+160], rbx
  mov [rdx+168], rsi
  mov [rdx+176], rdi
  mov [rdx+184], r12
  mov [rdx+192], r13
  mov [rdx+200], r14
  mov [rdx+208], r15
  mov [rdx+216], rbp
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
  mov rbx, [rsp+192]
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}.cfi_restore rbx{$endif}
  mov rsi, [rsp+200]
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}.cfi_restore rsi{$endif}
  mov rdi, [rsp+208]
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}.cfi_restore rdi{$endif}
  mov r12, [rsp+216]
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}.cfi_restore r12{$endif}
  mov r13, [rsp+224]
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}.cfi_restore r13{$endif}
  mov r14, [rsp+232]
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}.cfi_restore r14{$endif}
  mov r15, [rsp+240]
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}.cfi_restore r15{$endif}
  mov rbp, [rsp+248]
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}.cfi_restore rbp{$endif}
  add rsp, 264
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}.cfi_def_cfa_offset 8{$endif}
end;
{$pop}

{ ABI-only failures feed the existing failure list. They do not change
  the cross-compiler digest of portable forms. }
procedure RunXmmSaves;
var
  Expected: TCallerState;
  I: Integer;

  procedure Probe(Target: TXmmCall; const Name: AnsiString);
  var
    Actual: TCallerState;
    R: Integer;
  begin
    Actual := Expected;
    if XmmCallAndCapture(Target, Actual) <> $1122334455667788 then
      Check(False, Name + '-return');
    for R := 0 to High(Expected.Integers) do
      if Expected.Integers[R] <> Actual.Integers[R] then
        Check(False, Name + '-gpr' + AnsiString(IntToStr(R)));
    for R := 6 to 15 do
      if (Expected.Vectors[R, 0] <> Actual.Vectors[R, 0]) or (Expected.Vectors[R, 1] <> Actual.Vectors[R, 1]) then
        Check(False, Name + '-xmm' + AnsiString(IntToStr(R)));
  end;

begin
  for I := 6 to 15 do
  begin
    Expected.Vectors[I, 0] := $1234567800000000 + I;
    Expected.Vectors[I, 1] := $7654321000000000 + I;
  end;
  for I := 0 to High(Expected.Integers) do
    Expected.Integers[I] := $5748000010300000 + I;
  Probe(@GprOnly, 'abi-gpr');
  Probe(@MixedLarge, 'abi-large');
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
