{ Preserve the control register as well as sticky exception flags around the probe. }
{$if defined(DARWIN) and defined(CPUAARCH64) and not defined(IOS) and not defined(IPHONESIM)}
  {$define TEST_ARM_FP}
{$endif}

type
  TTestFPState = record
    {$ifdef TEST_ARM_FP}
    Control, Status: QWord;
    {$else}
    MXCSR: DWord;
    {$endif}
  end;

{$ifdef TEST_ARM_FP}
const
  FPExceptions = $9f;
  FPInexact = $10;

function ReadFPSR: QWord; assembler; nostackframe;
asm
  mrs x0,fpsr
end;

procedure WriteFPSR(Value: QWord); assembler; nostackframe;
asm
  msr fpsr,x0
end;
{$else}
const
  FPExceptions = $3f;
  FPInexact = $20;
{$endif}

function SaveTestFP: TTestFPState; inline;
begin
  {$ifdef TEST_ARM_FP}
  Result.Control := GetNativeFPUControlWord;
  Result.Status := ReadFPSR;
  {$else}
  Result.MXCSR := GetMXCSR;
  {$endif}
end;

procedure RestoreTestFP(const Saved: TTestFPState); inline;
begin
  {$ifdef TEST_ARM_FP}
  SetNativeFPUControlWord(Saved.Control);
  WriteFPSR(Saved.Status);
  {$else}
  SetMXCSR(Saved.MXCSR);
  {$endif}
end;

function TestFPFlags: DWord; inline;
begin
  {$ifdef TEST_ARM_FP}
  Result := ReadFPSR and FPExceptions;
  {$else}
  Result := GetMXCSR and FPExceptions;
  {$endif}
end;
