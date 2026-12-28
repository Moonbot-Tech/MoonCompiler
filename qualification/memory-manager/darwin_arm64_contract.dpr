program darwin_arm64_contract;

{$mode delphi}

uses
  mormot.core.fpcx64mm, cthreads, cwstring, SysUtils, Classes;

const
  Granule = 65536;
  Overhead = 40;
  StandbyLimit = (13 + 14 + 15 + 16) * Granule;
  Huge = PtrUInt(1) shl 60;
type
  TRelease = class(TThread)
    Block: pointer;
    procedure Execute; override;
  end;

procedure TRelease.Execute;
begin
  FreeMem(Block);
end;

procedure Check(Ok: boolean; const Message: string);
begin
  if not Ok then
  begin
    Writeln(StdErr, 'DARWIN_ARM64_MM_FAIL ', Message);
    Halt(1);
  end;
end;

procedure CheckStatus(ExpectedStandby: PtrUInt);
var
  Light: TMMStatus;
  Full: TMMFragmentationStatus;
begin
  Light := CurrentHeapStatus;
  Full := CurrentHeapFragmentationStatus;
  Check(Full.Errors = 0, 'invalid heap');
  Check(Full.LiveSmallBytes = Light.SmallBlocksSize, 'small counters');
  Check(Full.LiveLargeBytes = Light.Large.CurrentBytes, 'large counters');
  Check(Light.LargeStandbyBytes = ExpectedStandby, 'large standby');
  Check(Full.LargeReservedBytes = Full.LiveLargeBytes + ExpectedStandby, 'large mapped capacity');
  Check(Light.OsHeldBytes = Full.MediumReservedBytes + Full.MediumStandbyBytes + Full.LargeReservedBytes,
    'OS mappings');
end;

procedure CheckMedium;
var
  Above, P, Before: PByte;
  I: integer;
begin
  // Sequential medium feeds run from high addresses downwards.
  GetMem(Above, 70000);
  GetMem(P, 70000);
  Check(Above = P + MemSize(P) + SizeOf(pointer), 'adjacent blocks required');
  FillChar(P^, 70000, $37);
  FreeMem(Above);
  Before := P;
  ReallocMem(P, 120000);
  Check((P = Before) and (MemSize(P) >= 120000), 'in-place medium growth');
  for I := 0 to 69999 do
    Check(P[I] = $37, 'medium growth content');
  ReallocMem(P, 4096);
  Check((P = Before) and (MemSize(P) < 8192), 'in-place medium shrink');
  for I := 0 to 4095 do
    Check(P[I] = $37, 'medium shrink content');
  FreeMem(P);
end;

procedure CheckStandby;
var
  Blocks: array[13..16] of PByte;
  P: PByte;
  I: integer;
  Worker: TRelease;
  Before: PtrUInt;
begin
  for I := Low(Blocks) to High(Blocks) do
  begin
    GetMem(Blocks[I], I * Granule - Overhead);
    Check(PtrUInt(Blocks[I]) and 15 = 0, 'alignment');
    FillChar(Blocks[I]^, I * Granule - Overhead, $A7);
  end;
  Worker := TRelease.Create(true);
  Worker.Block := Blocks[13];
  Worker.Start;
  Worker.WaitFor;
  Check(Worker.FatalException = nil, 'remote release');
  Worker.Free;
  for I := 14 to 16 do
    FreeMem(Blocks[I]);
  CheckStatus(StandbyLimit);
  Before := CurrentHeapStatus.Large.CumulativeBytes;
  for I := Low(Blocks) to High(Blocks) do
  begin
    GetMem(P, I * Granule - Overhead);
    Check((P = Blocks[I]) and (MemSize(P) >= I * Granule - Overhead), 'exact-size reuse');
    FreeMem(P);
  end;
  Check(CurrentHeapStatus.Large.CumulativeBytes = Before, 'reuse made a new mapping');
  P := AllocMem(16 * Granule - Overhead);
  for I := 0 to 16 * Granule - Overhead - 1 do
    Check(P[I] = 0, 'reused payload exposed by AllocMem');
  FreeMem(P);
  P := GetMem(16 * Granule - Overhead + 1);
  FreeMem(P);
  CheckStatus(StandbyLimit);
  // Same slot as a larger cached mapping. A request for a smaller bucket
  // must not silently take that slot's capacity or retain both mappings.
  P := GetMem(9 * Granule - Overhead);
  Check(MemSize(P) = 9 * Granule - Overhead, 'standby size collision');
  FreeMem(P);
  CheckStatus(StandbyLimit - 4 * Granule);
end;

procedure CheckFailure;
var
  P, Original, Returned: pointer;
  N: PtrUInt;
begin
  P := GetMem(2 * 1024 * 1024);
  Original := P;
  N := MemSize(P);
  PByte(P)[N - 1] := $55;
  ReturnNilIfGrowHeapFails := true;
  try
    Returned := ReallocMem(P, Huge);
    Check((Returned = nil) and (P = Original) and (MemSize(P) = N) and
      (PByte(P)[N - 1] = $55), 'failed realloc lost ownership');
    Check(GetMem(High(PtrUInt)) = nil, 'size overflow');
  finally
    ReturnNilIfGrowHeapFails := false;
  end;
  CheckStatus(0);
  FreeMem(P);
end;

var
  P: pointer;
begin
  CheckMedium;
  CheckStandby;
  CheckFailure;
  P := GetMem(512000);
  FreeMem(P);
  CheckStatus(8 * Granule);
  Check(Compact and Compact, 'Compact activation');
  P := GetMem(512000);
  FreeMem(P);
  // The Compact worker may release other pools between snapshots.
  Check(CurrentHeapStatus.LargeStandbyBytes = 0, 'Compact retained a large block');
  Check(CurrentHeapFragmentationStatus.Errors = 0, 'Compact topology');
  {$ifdef FPCX64MM_DIAGNOSTIC}
  Fpcx64mmDebugVerifyHeap;
  {$endif}
  Writeln('DARWIN_ARM64_MM_PASS');
end.
