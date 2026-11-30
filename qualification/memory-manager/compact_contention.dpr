program compact_contention;
{$mode delphi}{$Q-}{$R-}

uses mormot.core.fpcx64mm, {$ifdef UNIX}cthreads,{$endif}
  Classes, SysUtils, System.Diagnostics;

const
  Threads = 8;
  Batches = 12000;
  Operations = 64;
  LastBucket = 5000;
type
  THistogram = array[0..LastBucket] of integer;
  TWorker = class(TThread)
    Id: integer;
    Histogram: THistogram;
    procedure Execute; override;
  end;
var
  Ready, StartWork: LongInt;
  {$ifdef MM_CAPTURE_REPLAY}
  WorkUntil: QWord;
  {$endif}

procedure ReleaseSlot(P: PByte); inline;
begin
  {$ifdef MM_CAPTURE_REPLAY}
  mormot.core.fpcx64mm._FreeMem(P);
  {$else}
  FreeMem(P);
  {$endif}
end;

procedure TWorker.Execute;
var
  Slots: array[0..63] of PByte;
  Seed: cardinal;
  Before, Ticks, Bucket: Int64;
  Batch, I, Slot, Size: integer;
begin
  FillChar(Slots, SizeOf(Slots), 0);
  Seed := 12345 + Id;
  InterlockedIncrement(Ready);
  while InterlockedExchangeAdd(StartWork, 0) = 0 do Sleep(1);
  Batch := 0;
  repeat
    Before := TStopwatch.GetTimeStamp;
    for I := 1 to Operations do
    begin
      Seed := Seed * 1664525 + 1013904223;
      Slot := Seed shr 26;
      if Slots[Slot] = nil then
      begin
        Size := 16 + ((Seed shr 8) and 2047);
        if (Seed and 15) = 0 then Inc(Size, 8192);
        {$ifdef MM_CAPTURE_REPLAY}
        Slots[Slot] := mormot.core.fpcx64mm._GetMem(Size);
        {$else}
        GetMem(Slots[Slot], Size);
        {$endif}
        Slots[Slot]^ := Slot;
        Slots[Slot][Size - 1] := 1;
      end
      else
      begin
        if Slots[Slot]^ <> Slot then Halt(1);
        ReleaseSlot(Slots[Slot]);
        Slots[Slot] := nil;
      end;
    end;
    Ticks := TStopwatch.GetTimeStamp - Before;
    Bucket := Ticks * 10000000 div TStopwatch.Frequency;
    if Bucket > LastBucket then Bucket := LastBucket;
    Inc(Histogram[Bucket]);
    Inc(Batch);
  until (Batch >= Batches)
    {$ifdef MM_CAPTURE_REPLAY}and ((Batch and 255) = 0) and (GetTickCount64 >= WorkUntil){$endif};
  for Slot := Low(Slots) to High(Slots) do ReleaseSlot(Slots[Slot]);
end;

function Percentile(const Histogram: THistogram; Samples: Int64; Percent: integer): double;
var
  I, Seen: integer;
begin
  Seen := 0;
  for I := Low(Histogram) to High(Histogram) do
  begin
    Inc(Seen, Histogram[I]);
    if Int64(Seen) * 100 >= Samples * Percent then exit(I / 10);
  end;
  Halt(1);
end;

var
  Workers: array[1..Threads] of TWorker;
  Histogram: THistogram;
  I, Bin: integer;
  Samples: Int64;
begin
  {$ifdef MM_CAPTURE_REPLAY}
  if (ParamCount <> 2) or ((ParamStr(2) <> 'normal') and (ParamStr(2) <> 'compact')) then Halt(2);
  SeedCapturedHeap;
  SampleCapturedHeap('baseline');
  if ParamStr(2) = 'compact' then
    if not Compact then Halt(1);
  Sleep(8500);
  SampleCapturedHeap('idle');
  {$else}
  if (ParamCount > 1) or ((ParamCount = 1) and (ParamStr(1) <> '--compact')) then Halt(2);
  if ParamCount = 1 then
    if not Compact then Halt(1);
  {$endif}
  for I := Low(Workers) to High(Workers) do
  begin
    Workers[I] := TWorker.Create(true);
    Workers[I].Id := I;
    Workers[I].Start;
  end;
  while InterlockedExchangeAdd(Ready, 0) <> Threads do Sleep(1);
  {$ifdef MM_CAPTURE_REPLAY}
  WorkUntil := GetTickCount64 + 10000; // overlap the allocator's eight-second maintenance interval
  {$endif}
  InterlockedExchange(StartWork, 1);
  for I := Low(Workers) to High(Workers) do
  begin
    Workers[I].WaitFor;
    if Workers[I].FatalException <> nil then Halt(1);
    for Bin := Low(Histogram) to High(Histogram) do Inc(Histogram[Bin], Workers[I].Histogram[Bin]);
    Workers[I].Free;
  end;
  for Bin := Low(Histogram) to High(Histogram) do Inc(Samples, Histogram[Bin]);
  Writeln('batch_ops=', Operations, ' p50_us=', Percentile(Histogram, Samples, 50):0:1,
    ' p95_us=', Percentile(Histogram, Samples, 95):0:1, ' p99_us=', Percentile(Histogram, Samples, 99):0:1);
  {$ifdef MM_CAPTURE_REPLAY}
  Writeln('OPERATIONS ', Samples * Operations);
  SampleCapturedHeap('work_done');
  CheckCapturedPayload;
  Writeln('LIVE_PAYLOAD_PASS');
  {$endif}
end.
