program darwin_arm64_injected;

{$mode delphi}

uses
  mm_late_reference, darwin_private_mm, cthreads, cwstring, SysUtils, Classes;

procedure Check(Ok: boolean; const Message: string);
begin
  if not Ok then
  begin
    Writeln(StdErr, 'DARWIN_ARM64_INJECTED_FAIL ', Message);
    Halt(1);
  end;
end;

// Exhaust any initial prefetch and feed space. Refuse the first new
// mapping, then retry the same allocation with the same owner.
procedure CheckRefill(Size: PtrUInt; RaiseOOM: boolean);
var
  Blocks: array[0..4095] of pointer;
  I, Count: integer;
  Raised: boolean;
  P: pointer;
begin
  Count := 0;
  Raised := false;
  ReturnNilIfGrowHeapFails := not RaiseOOM;
  try
    MapFailures := 1;
    try
      repeat
        P := GetMem(Size);
        if P = nil then break;
        Check(Count < Length(Blocks), 'no refill');
        Blocks[Count] := P;
        Inc(Count);
      until false;
    except
      on E: EOutOfMemory do Raised := true;
    end;
  finally
    ReturnNilIfGrowHeapFails := false;
  end;
  Check((MapFailures = 0) and (Raised = RaiseOOM), 'incorrect failure mode');
  P := GetMem(Size);
  Check((P <> nil) and (MemSize(P) >= Size), 'refill retry');
  FreeMem(P);
  for I := 0 to Count - 1 do
    FreeMem(Blocks[I]);
  Check(CurrentHeapFragmentationStatus.Errors = 0, 'refill topology');
end;

procedure CheckReclaim;
var
  Blocks: array[0..63] of PByte;
  I: integer;
  Deadline: QWord;

  function Adjacent(A, B: PByte): boolean;
  begin
    result := (A + MemSize(A) + 8 = B) or (B + MemSize(B) + 8 = A);
  end;

begin
  Check(Compact, 'Compact');
  for I := 0 to High(Blocks) do
  begin
    GetMem(Blocks[I], 70000);
    FillChar(Blocks[I]^, 70000, I);
  end;
  // Leave one complete touched page inside a hole with live neighbours.
  I := 1;
  while (I < High(Blocks)) and
        (not Adjacent(Blocks[I - 1], Blocks[I]) or not Adjacent(Blocks[I], Blocks[I + 1])) do
    Inc(I);
  Check(I < High(Blocks), 'no interior hole');
  WatchedAddress := PtrUInt(Blocks[I]) + 32768;
  FreeMem(Blocks[I]);
  Blocks[I] := nil;
  Deadline := GetTickCount64 + 15000;
  while (InterlockedExchangeAdd(DiscardResult, 0) = 0) and (GetTickCount64 < Deadline) do
    Sleep(40);
  Check(DiscardResult = 1, 'madvise did not return the watched page');
  for I := 0 to High(Blocks) do
    if Blocks[I] <> nil then
    begin
      Check((Blocks[I][0] = I) and (Blocks[I][69999] = I), 'damaged neighbour');
      FreeMem(Blocks[I]);
    end;
end;

var
  P: pointer;
begin
  SetLength(LateValue, 2048);
  LateValue[2048] := 'Z';
  CheckRefill(2300, false);
  CheckRefill(2300, true);
  CheckRefill(100500, false);
  CheckRefill(100500, true);
  GetMem(P, 512000);
  FreeMem(P);
  Check(CurrentHeapStatus.LargeStandbyBytes > 0, 'standby setup');
  MapFailures := 1;
  GetMem(P, 2000000);
  Check((MapFailures = 0) and (P <> nil) and (CurrentHeapStatus.LargeStandbyBytes = 0),
    'one-shot recovery from mapping failure');
  FreeMem(P);
  CheckReclaim;
  Writeln('DARWIN_ARM64_INJECTED_PASS');
end.
