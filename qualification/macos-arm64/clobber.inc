{ Volatile integer registers, excluding Apple's reserved X18, and the
  volatile low 64 bits of the floating-point registers. }
procedure Clobber; assembler; nostackframe;
asm
  mov x0,#23130
  mov x1,x0
  mov x2,x0
  mov x3,x0
  mov x4,x0
  mov x5,x0
  mov x6,x0
  mov x7,x0
  mov x8,x0
  mov x9,x0
  mov x10,x0
  mov x11,x0
  mov x12,x0
  mov x13,x0
  mov x14,x0
  mov x15,x0
  mov x16,x0
  mov x17,x0
  fmov d0,x0
  fmov d1,x0
  fmov d2,x0
  fmov d3,x0
  fmov d4,x0
  fmov d5,x0
  fmov d6,x0
  fmov d7,x0
  fmov d16,x0
  fmov d17,x0
  fmov d18,x0
  fmov d19,x0
  fmov d20,x0
  fmov d21,x0
  fmov d22,x0
  fmov d23,x0
  fmov d24,x0
  fmov d25,x0
  fmov d26,x0
  fmov d27,x0
  fmov d28,x0
  fmov d29,x0
  fmov d30,x0
  fmov d31,x0
end;
