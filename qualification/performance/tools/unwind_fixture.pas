unit unwind_fixture;

{ The negative control of the unwind check (unwind_frames.py, run by
  qualification/build-driver/rtl_asm_layout_gate.py): hand-written routines whose unwind
  information is right (Good*) and routines that move the stack without saying so or say it
  wrong (Bad*).  The gate compiles this unit with the toolchain under test and fails unless
  every Bad* routine is reported and no Good* one is.  GoodPushAtt describes its save through
  the AT&T reader, the others through the Intel one. }

{$mode objfpc}
{$asmmode intel}

interface

procedure GoodLeaf;
procedure GoodPush;
procedure GoodAlloc;
procedure GoodPushAtt;
procedure BadPushSilent;
procedure BadAllocSilent;
procedure BadPushEarly;
{$ifdef LINUX}
procedure BadPushUntold;
procedure BadPushPremature;
procedure BadPushStale;
procedure BadPushCall;
procedure BadPushStore;
procedure BadPushReuse;
procedure GoodPopRedZone;
{$endif}
procedure GoodMov;
procedure BadMovEarly;
procedure BadMovSlot;
procedure BadMovLocal;
procedure BadMovReload;
procedure BadMovBranch;
{$ifdef LINUX}
procedure BadMovReleased;
procedure BadMovRetired;
procedure GoodRedZone;
{$else}
procedure BadMovUntold;
{$endif}

implementation

procedure GoodLeaf; assembler; nostackframe;
asm
  mov rax, rcx
end;

procedure GoodPush; assembler; nostackframe;
asm
  push rbx
  {$ifdef WIN64}
  .seh_pushreg rbx
  .seh_endprologue
  {$endif}
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}
  .cfi_def_cfa_offset 16
  .cfi_offset rbx, -16
  {$endif}
  xor ebx, ebx
  pop rbx
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}
  .cfi_def_cfa_offset 8
  .cfi_restore rbx
  {$endif}
end;

procedure GoodAlloc; assembler; nostackframe;
asm
  sub rsp, 24
  {$ifdef WIN64}
  .seh_stackalloc 24
  .seh_endprologue
  {$endif}
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}
  .cfi_def_cfa_offset 32
  {$endif}
  mov [rsp], rax
  add rsp, 24
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}
  .cfi_def_cfa_offset 8
  {$endif}
end;

{$asmmode att}
procedure GoodPushAtt; assembler; nostackframe;
asm
  pushq %rbx
  {$ifdef WIN64}
  .seh_pushreg %rbx
  .seh_endprologue
  {$endif}
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}
  .cfi_def_cfa_offset 16
  .cfi_offset %rbx, -16
  {$endif}
  xorl %ebx, %ebx
  popq %rbx
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}
  .cfi_def_cfa_offset 8
  .cfi_restore %rbx
  {$endif}
end;
{$asmmode intel}

{ a callee-saved register pushed and nothing told }
procedure BadPushSilent; assembler; nostackframe;
asm
  push rbx
  xor ebx, ebx
  pop rbx
end;

{ stack allocated and nothing told }
procedure BadAllocSilent; assembler; nostackframe;
asm
  sub rsp, 24
  mov [rsp], rax
  add rsp, 24
end;

{ told, but not where it happens: Win64 - the directive in front of its push (the unwinder
  takes the push for done an instruction early); Linux - the CFA one slot off }
procedure BadPushEarly; assembler; nostackframe;
asm
  {$ifdef WIN64}
  .seh_pushreg rbx
  push rbx
  .seh_endprologue
  {$endif}
  {$ifdef LINUX}
  push rbx
  .cfi_def_cfa_offset 24
  .cfi_offset rbx, -16
  {$endif}
  xor ebx, ebx
  pop rbx
  {$ifdef FPC_HAS_ASM_CFI_OFFSET}
  .cfi_def_cfa_offset 8
  .cfi_restore rbx
  {$endif}
end;

{$ifdef LINUX}
{ the CFA follows the push, the saved register is not told: an unwind through the frame
  would hand the caller the register the routine left there }
procedure BadPushUntold; assembler; nostackframe;
asm
  push rbx
  .cfi_def_cfa_offset 16
  xor ebx, ebx
  pop rbx
  .cfi_def_cfa_offset 8
end;

{ The CFA is correct throughout. Only the register rule is misplaced. }
procedure BadPushPremature; assembler; nostackframe;
asm
  .cfi_offset rbx, -16
  push rbx
  .cfi_def_cfa_offset 16
  xor ebx, ebx
  pop rbx
  .cfi_restore rbx
  .cfi_def_cfa_offset 8
end;

procedure BadPushStale; assembler; nostackframe;
asm
  push rbx
  .cfi_def_cfa_offset 16
  .cfi_offset rbx, -16
  xor ebx, ebx
  pop rbx
  .cfi_def_cfa_offset 8
  mov [rsp-8], rdi
end;

procedure BadPushCall; assembler; nostackframe;
asm
  push rbp
  .cfi_def_cfa_offset 16
  .cfi_offset rbp, -16
  push rbx
  .cfi_def_cfa_offset 24
  .cfi_offset rbx, -24
  pop rbx
  .cfi_def_cfa_offset 16
  call GoodLeaf
  .cfi_restore rbx
  pop rbp
  .cfi_restore rbp
  .cfi_def_cfa_offset 8
end;

procedure BadPushStore; assembler; nostackframe;
asm
  push rbx
  .cfi_def_cfa_offset 16
  .cfi_offset rbx, -16
  mov [rsp+4], edi
  pop rbx
  .cfi_restore rbx
  .cfi_def_cfa_offset 8
end;

procedure BadPushReuse; assembler; nostackframe;
asm
  push rbx
  .cfi_def_cfa_offset 16
  .cfi_offset rbx, -16
  pop rbx
  .cfi_def_cfa_offset 8
  push rdi
  .cfi_def_cfa_offset 16
  nop
  .cfi_restore rbx
  pop rdi
  .cfi_def_cfa_offset 8
end;

{ GCC leaves both register rules in force through the return. }
procedure GoodPopRedZone; assembler; nostackframe;
asm
  push rbp
  .cfi_def_cfa_offset 16
  .cfi_offset rbp, -16
  push rbx
  .cfi_def_cfa_offset 24
  .cfi_offset rbx, -24
  pop rbx
  .cfi_def_cfa_offset 16
  shl rax, 1
  and eax, edx
  test eax, eax
  pop rbp
  .cfi_def_cfa_offset 8
end;
{$endif}

{ Keep the address and width tests independent of register values at runtime. }
procedure GoodMov; assembler; nostackframe;
asm
  sub rsp, 40
  {$ifdef WIN64}
  .seh_stackalloc 40
  movdqa [rsp+16], xmm6
  .seh_savexmm xmm6, 16
  .seh_endprologue
  lea rax, [rsp+32]
  movdqa xmm6, [rsp+16]
  {$else}
  .cfi_def_cfa_offset 48
  mov [rsp+16], rbx
  .cfi_offset rbx, -32
  lea rax, [rsp+24]
  mov rbx, [rsp+16]
  .cfi_restore rbx
  {$endif}
  add rsp, 40
  {$ifdef LINUX}.cfi_def_cfa_offset 8{$endif}
end;

procedure BadMovEarly; assembler; nostackframe;
asm
  sub rsp, 24
  {$ifdef WIN64}
  .seh_stackalloc 24
  .seh_savereg rbx, 0
  {$else}
  .cfi_def_cfa_offset 32
  .cfi_offset rbx, -32
  {$endif}
  mov [rsp], rbx
  {$ifdef WIN64}.seh_endprologue{$endif}
  xor ebx, ebx
  mov rbx, [rsp]
  {$ifdef LINUX}.cfi_restore rbx{$endif}
  add rsp, 24
  {$ifdef LINUX}.cfi_def_cfa_offset 8{$endif}
end;

procedure BadMovSlot; assembler; nostackframe;
asm
  sub rsp, 40
  {$ifdef WIN64}
  .seh_stackalloc 40
  movdqa [rsp], xmm6
  .seh_savexmm xmm6, 16
  .seh_endprologue
  movdqa xmm6, [rsp]
  {$else}
  .cfi_def_cfa_offset 48
  mov [rsp], rbx
  .cfi_offset rbx, -32
  mov rbx, [rsp]
  .cfi_restore rbx
  {$endif}
  add rsp, 40
  {$ifdef LINUX}.cfi_def_cfa_offset 8{$endif}
end;

procedure BadMovLocal; assembler; nostackframe;
asm
  sub rsp, 40
  {$ifdef WIN64}
  .seh_stackalloc 40
  movdqa [rsp+16], xmm6
  .seh_savexmm xmm6, 16
  .seh_endprologue
  lea rcx, [rsp+24]
  movdqa xmm6, [rsp+16]
  {$else}
  .cfi_def_cfa_offset 48
  mov [rsp+16], rbx
  .cfi_offset rbx, -32
  mov [rsp+12], rax
  mov rbx, [rsp+16]
  .cfi_restore rbx
  {$endif}
  add rsp, 40
  {$ifdef LINUX}.cfi_def_cfa_offset 8{$endif}
end;

procedure BadMovBranch; assembler; nostackframe;
asm
  sub rsp, 24
  {$ifdef WIN64}.seh_stackalloc 24{$else}.cfi_def_cfa_offset 32{$endif}
  mov [rsp], rbx
  {$ifdef WIN64}
  .seh_savereg rbx, 0
  .seh_endprologue
  {$else}
  .cfi_offset rbx, -32
  {$endif}
  xor ebx, ebx
  test ecx, ecx
  jz @done
  mov rbx, [rsp]
@done:
  {$ifdef LINUX}.cfi_restore rbx{$endif}
  add rsp, 24
  {$ifdef LINUX}.cfi_def_cfa_offset 8{$endif}
end;

procedure BadMovReload; assembler; nostackframe;
asm
  sub rsp, 24
  {$ifdef WIN64}.seh_stackalloc 24{$else}.cfi_def_cfa_offset 32{$endif}
  mov [rsp], rbx
  {$ifdef WIN64}
  .seh_savereg rbx, 0
  .seh_endprologue
  {$else}
  .cfi_offset rbx, -32
  {$endif}
  xor ebx, ebx
  mov rbx, [rsp+8]
  {$ifdef LINUX}.cfi_restore rbx{$endif}
  add rsp, 24
  {$ifdef LINUX}.cfi_def_cfa_offset 8{$endif}
end;

{$ifdef LINUX}
procedure GoodRedZone; assembler; nostackframe;
asm
  test ecx, ecx
  jz @done
  push rbp
  .cfi_def_cfa_offset 16
  .cfi_offset rbp, -16
  mov [rsp-128], rbx
  .cfi_offset rbx, -144
  xor ebx, ebx
  mov rbx, [rsp-128]
  .cfi_restore rbx
  pop rbp
  .cfi_restore rbp
  .cfi_def_cfa_offset 8
@done:
  nop
end;

procedure BadMovRetired; assembler; nostackframe;
asm
  sub rsp, 24
  .cfi_def_cfa_offset 32
  mov [rsp], rbx
  .cfi_offset rbx, -32
  xor ebx, ebx
  .cfi_restore rbx
  mov rbx, [rsp]
  add rsp, 24
  .cfi_def_cfa_offset 8
end;

procedure BadMovReleased; assembler; nostackframe;
asm
  sub rsp, 24
  .cfi_def_cfa_offset 32
  mov [rsp], rbx
  .cfi_offset rbx, -32
  xor ebx, ebx
  mov rbx, [rsp]
  add rsp, 24
  .cfi_def_cfa_offset 8
end;
{$else}
procedure BadMovUntold; assembler; nostackframe;
asm
  sub rsp, 24
  .seh_stackalloc 24
  movdqa [rsp], xmm6
  .seh_endprologue
  pxor xmm6, xmm6
  movdqa xmm6, [rsp]
  add rsp, 24
end;
{$endif}

end.
