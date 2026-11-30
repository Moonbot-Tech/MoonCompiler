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
  for Batch := 1 to Batches do
  begin
    Before := TStopwatch.GetTimeStamp;
    for I := 1 to Operations do
    begin
      Seed := Seed * 1664525 + 1013904223;
      Slot := Seed shr 26;
      if Slots[Slot] = nil then
      begin
        Size := 16 + ((Seed shr 8) and 2047);
        if (Seed and 15) = 0 then Inc(Size, 8192);
        GetMem(Slots[Slot], Size);
        Slots[Slot]^ := Slot;
        Slots[Slot][Size - 1] := 1;
      end
      else
      begin
        if Slots[Slot]^ <> Slot then Halt(1);
        FreeMem(Slots[Slot]);
        Slots[Slot] := nil;
      end;
    end;
    Ticks := TStopwatch.GetTimeStamp - Before;
    Bucket := Ticks * 10000000 div TStopwatch.Frequency;
    if Bucket > LastBucket then Bucket := LastBucket;
    Inc(Histogram[Bucket]);
  end;
  for Slot := Low(Slots) to High(Slots) do FreeMem(Slots[Slot]);
end;

function Percentile(const Histogram: THistogram; Percent: integer): double;
var
  I, Seen: integer;
begin
  Seen := 0;
  for I := Low(Histogram) to High(Histogram) do
  begin
    Inc(Seen, Histogram[I]);
    if Seen * 100 >= Threads * Batches * Percent then exit(I / 10);
  end;
  Halt(1);
end;

var
  Workers: array[1..Threads] of TWorker;
  Histogram: THistogram;
  I, Bin: integer;
begin
  if (ParamCount > 1) or ((ParamCount = 1) and (ParamStr(1) <> '--compact')) then Halt(2);
  if ParamCount = 1 then
    if not Compact then Halt(1);
  for I := Low(Workers) to High(Workers) do
  begin
    Workers[I] := TWorker.Create(true);
    Workers[I].Id := I;
    Workers[I].Start;
  end;
  while InterlockedExchangeAdd(Ready, 0) <> Threads do Sleep(1);
  InterlockedExchange(StartWork, 1);
  for I := Low(Workers) to High(Workers) do
  begin
    Workers[I].WaitFor;
    if Workers[I].FatalException <> nil then Halt(1);
    for Bin := Low(Histogram) to High(Histogram) do Inc(Histogram[Bin], Workers[I].Histogram[Bin]);
    Workers[I].Free;
  end;
  Writeln('batch_ops=', Operations, ' p50_us=', Percentile(Histogram, 50):0:1,
    ' p95_us=', Percentile(Histogram, 95):0:1, ' p99_us=', Percentile(Histogram, 99):0:1);
end.
