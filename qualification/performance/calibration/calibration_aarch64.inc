function AsmAddChain(Seed: UInt64; Rounds: NativeUInt): UInt64; assembler; nostackframe;
asm
  cbz x1, .Ldone
.Lround:
  add x0, x0, #1
  add x0, x0, #2
  add x0, x0, #3
  add x0, x0, #4
  add x0, x0, #5
  add x0, x0, #6
  add x0, x0, #7
  add x0, x0, #8
  add x0, x0, #9
  add x0, x0, #10
  add x0, x0, #11
  add x0, x0, #12
  add x0, x0, #13
  add x0, x0, #14
  add x0, x0, #15
  add x0, x0, #16
  add x0, x0, #17
  add x0, x0, #18
  add x0, x0, #19
  add x0, x0, #20
  add x0, x0, #21
  add x0, x0, #22
  add x0, x0, #23
  add x0, x0, #24
  add x0, x0, #25
  add x0, x0, #26
  add x0, x0, #27
  add x0, x0, #28
  add x0, x0, #29
  add x0, x0, #30
  add x0, x0, #31
  add x0, x0, #32
  add x0, x0, #33
  add x0, x0, #34
  add x0, x0, #35
  add x0, x0, #36
  add x0, x0, #37
  add x0, x0, #38
  add x0, x0, #39
  add x0, x0, #40
  add x0, x0, #41
  add x0, x0, #42
  add x0, x0, #43
  add x0, x0, #44
  add x0, x0, #45
  add x0, x0, #46
  add x0, x0, #47
  add x0, x0, #48
  add x0, x0, #49
  add x0, x0, #50
  add x0, x0, #51
  add x0, x0, #52
  add x0, x0, #53
  add x0, x0, #54
  add x0, x0, #55
  add x0, x0, #56
  add x0, x0, #57
  add x0, x0, #58
  add x0, x0, #59
  add x0, x0, #60
  add x0, x0, #61
  add x0, x0, #62
  add x0, x0, #63
  add x0, x0, #64
  subs x1, x1, #1
  b.ne .Lround
.Ldone:
end;

function AsmMixedChain(Seed: UInt64; Rounds: NativeUInt): UInt64; assembler; nostackframe;
asm
  cbz x1, .Ldone
  mov x2, #3
  mov x3, #5
  mov x4, #9
  movz w5, #0x5a5a
  movk w5, #0x5a5a, lsl #16
  movz w6, #0x33cc
  movk w6, #0x33cc, lsl #16
  movz w7, #0x0f0f
  movk w7, #0x0f0f, lsl #16
.Lround:
  mul x0, x0, x2
  add x0, x0, #17
  ror x0, x0, #13
  mul x0, x0, x3
  eor x0, x0, x5
  ror x0, x0, #57
  mul x0, x0, x4
  add x0, x0, #31
  ror x0, x0, #11
  mul x0, x0, x2
  eor x0, x0, x6
  ror x0, x0, #47
  mul x0, x0, x3
  add x0, x0, #47
  ror x0, x0, #19
  eor x0, x0, x7
  subs x1, x1, #1
  b.ne .Lround
.Ldone:
end;

function AsmMemoryRead(Data: Pointer; Count: NativeUInt): UInt64; assembler; nostackframe;
asm
  mov x2, x0
  mov x0, #0
  cbz x1, .Ldone
.Lloop:
  ldp x3, x4, [x2]
  ldp x5, x6, [x2, #16]
  ldp x7, x8, [x2, #32]
  ldp x9, x10, [x2, #48]
  add x0, x0, x3
  add x0, x0, x4
  add x0, x0, x5
  add x0, x0, x6
  add x0, x0, x7
  add x0, x0, x8
  add x0, x0, x9
  add x0, x0, x10
  add x2, x2, #64
  subs x1, x1, #8
  b.ne .Lloop
.Ldone:
end;

function AsmMemoryWrite(Data: Pointer; Count: NativeUInt; Seed: UInt64): UInt64; assembler; nostackframe;
asm
  cbz x1, .Ldone
.Lloop:
  stp x2, x2, [x0]
  stp x2, x2, [x0, #16]
  stp x2, x2, [x0, #32]
  stp x2, x2, [x0, #48]
  add x0, x0, #64
  add x2, x2, #1
  subs x1, x1, #8
  b.ne .Lloop
.Ldone:
  mov x0, x2
end;
