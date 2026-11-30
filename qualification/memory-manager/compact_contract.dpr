program compact_contract;

{$mode delphi}

uses
  mormot.core.fpcx64mm,
  {$ifdef UNIX}cthreads,{$endif}
  SysUtils, Classes;

const
  BlockCount = 256;
  Sizes: array[0..11] of integer =
    (1, 15, 128, 253, 1000, 2599, 2608, 4096, 32768, 65536, 245760, 1351680);
var
  Old: array[0..High(Sizes), 0..3] of PByte;
  Blocks: array[0..BlockCount - 1] of PByte;

procedure Require(Condition: boolean; const Msg: string);
begin
  if Condition then exit;
  Writeln(StdErr, Msg);
  Halt(1);
end;

procedure Verify(P: PByte; Size: integer; Pattern: byte);
var
  I: integer;
begin
  for I := 0 to Size - 1 do
    Require(P[I] = Pattern, 'allocation contents changed');
end;

type
  TReleaseWorker = class(TThread)
    procedure Execute; override;
  end;

procedure TReleaseWorker.Execute;
var
  I, J: integer;
  P: Pointer;
begin
  for I := Low(Sizes) to High(Sizes) do
    for J := 0 to High(Old[I]) do
    begin
      P := Old[I, J];
      ReallocMem(P, Sizes[I] * 2 + 16);
      Verify(P, Sizes[I], I + J);
      FreeMem(P);
    end;
end;

function BlockSize(I: integer): integer;
begin
  Result := 65536 + (I mod 8) * 256;
end;

{$ifdef LINUX}
function mincore(Address: pointer; Size: PtrUInt; Vector: PByte): LongInt; cdecl; external 'c';

function InteriorPageResident(P: PByte): boolean;
var
  Vector: byte;
begin
  P := Pointer((PtrUInt(P) + 8191) and not PtrUInt(4095));
  Require(mincore(P, 4096, @Vector) = 0, 'live neighbors must keep the mapping');
  Result := Odd(Vector);
end;
{$endif}

var
  I, J: integer;
  Small, Medium: pointer;
  {$ifdef LINUX}
  Hole: integer;
  Deadline: QWord;
  {$endif}
  Worker: TReleaseWorker;
  Status: TMMFragmentationStatus;
begin
  for I := Low(Sizes) to High(Sizes) do
    for J := 0 to High(Old[I]) do
    begin
      GetMem(Old[I, J], Sizes[I]);
      FillChar(Old[I, J]^, Sizes[I], I + J);
    end;
  GetMem(Small, 1200);
  GetMem(Medium, 54928);
  Fpcx64mmTestLockSmallBlockType(Small, true);
  FreeMem(Small);
  Require(Fpcx64mmTestSmallLastFreeCount(Small) <> 0, 'small block must enter the deferred list');
  Fpcx64mmTestLockSmallBlockType(Small, false);
  Fpcx64mmTestLockMedium(Medium, true);
  FreeMem(Medium);
  Require(Fpcx64mmTestMediumLastFree(Medium) = Medium, 'medium block must enter the deferred list');
  Fpcx64mmTestLockMedium(Medium, false);
  if ParamStr(1) = 'off' then
  begin
    Status := CurrentHeapFragmentationStatus;
    Require((Status.Errors = 0) and (Status.MediumPrefetches > 0), 'missing default standby pools');
    Sleep(9000); // one maintenance interval; both lists are unlocked and eligible
    Require(Fpcx64mmTestSmallLastFreeCount(Small) <> 0, 'inactive Compact drained small blocks');
    Require(Fpcx64mmTestMediumLastFree(Medium) = Medium, 'inactive Compact drained medium blocks');
    Require(CurrentHeapFragmentationStatus.MediumPrefetches = Status.MediumPrefetches, 'inactive Compact changed standby pools');
    for I := Low(Sizes) to High(Sizes) do
      for J := 0 to High(Old[I]) do
      begin
        Verify(Old[I, J], Sizes[I], I + J);
        FreeMem(Old[I, J]);
      end;
    Writeln('COMPACT_INACTIVE_PASS');
    exit;
  end;
  Require(Compact, 'first Compact failed');
  Require(Compact, 'repeated Compact failed');
  Worker := TReleaseWorker.Create(false);
  Worker.WaitFor;
  Require(Worker.FatalException = nil, 'cross-thread realloc or free failed');
  Worker.Free;

  for I := Low(Blocks) to High(Blocks) do
  begin
    GetMem(Blocks[I], BlockSize(I));
    FillChar(Blocks[I]^, BlockSize(I), I);
  end;
  {$ifdef LINUX}
  Hole := 1;
  while (Hole < High(Blocks)) and
        ((PtrUInt(Blocks[Hole - 1]) shr 21 <> PtrUInt(Blocks[Hole]) shr 21) or
         (PtrUInt(Blocks[Hole + 1]) shr 21 <> PtrUInt(Blocks[Hole]) shr 21)) do
    Inc(Hole, 2);
  Require(Hole < High(Blocks), 'no hole between live neighbors in a 2 MiB-aligned pool');
  Require(InteriorPageResident(Blocks[Hole]), 'freshly written page must be resident');
  {$endif}
  for I := 0 to BlockCount div 2 - 1 do
    FreeMem(Blocks[I * 2 + 1]);
  {$ifdef LINUX}
  Deadline := GetTickCount64 + 15000;
  while InteriorPageResident(Blocks[Hole]) and (GetTickCount64 < Deadline) do
    Sleep(50);
  Require(not InteriorPageResident(Blocks[Hole]), 'idle worker did not return the touched page');
  {$else}
  // On Windows even discarded pages remain committed. Exercise their reuse
  // after the maintenance interval without relying on working-set eviction.
  Sleep(9000);
  {$endif}
  Status := CurrentHeapFragmentationStatus;
  Require((Status.Errors = 0) and (Status.DeferredFreeBytes = 0) and (Status.MediumPrefetches = 0) and
    (Status.FreeMediumBytes >= 1024 * 1024), 'fragmented heap or standby count');
  for I := Low(Blocks) to High(Blocks) do
    if Odd(I) then
    begin
      Blocks[I] := AllocMem(BlockSize(I));
      Verify(Blocks[I], BlockSize(I), 0);
    end
    else
      Verify(Blocks[I], BlockSize(I), I);
  for I := High(Blocks) downto Low(Blocks) do
    FreeMem(Blocks[I]);
  Require(CurrentHeapFragmentationStatus.Errors = 0, 'drained heap');
  Writeln('COMPACT_CONTRACT_PASS');
end.
