{ A sparse bit map is updated through a pointer. Advancing across a byte
  retires that byte, but must leave a future byte intact. }

type
  TBreadthSequence = record
    Head: Integer;
    Ready: array[0..1] of Byte;
  end;
  PBreadthReadyByte = ^Byte;

procedure BreadthMarkSequence(var Queue: TBreadthSequence; Slot: Integer);
var
  Lane: PBreadthReadyByte;
  Position: Integer;
begin
  If (Slot < Queue.Head) or (Slot > 15) then
    Exit;
  Lane := @Queue.Ready[Slot shr 3];
  Lane^ := Lane^ or Byte(1 shl (Slot and 7));
  while Queue.Head <= 15 do begin
    Position := Queue.Head and 7;
    If (Queue.Ready[Queue.Head shr 3] and Byte(1 shl Position)) = 0 then
      Break;
    If Position = 7 then
      Queue.Ready[Queue.Head shr 3] := 0;
    Inc(Queue.Head);
  end;
end;

procedure RunBreadthSparseSequence;
const
  Arrivals: array[0..12] of Integer = (9, 7, 11, 7, 6, 10, 8, 7, 31, 14, 15, 13, 12);
  Heads: array[0..12] of Integer = (6, 6, 6, 6, 8, 8, 12, 12, 12, 12, 12, 12, 16);
  FirstBytes: array[0..12] of Byte = (0, $80, $80, $80, 0, 0, 0, 0, 0, 0, 0, 0, 0);
  SecondBytes: array[0..12] of Byte = ($02, $02, $0A, $0A, $0A, $0E, $0F, $0F, $0F, $4F, $CF, $EF, 0);
var
  Queue: TBreadthSequence;
  I: Integer;
begin
  Queue.Head := Integer(OpaqueI(6));
  Queue.Ready[0] := 0;
  Queue.Ready[1] := 0;
  for I := Low(Arrivals) to High(Arrivals) do begin
    BreadthMarkSequence(Queue, Integer(OpaqueI(Arrivals[I])));
    Check(Queue.Head = Heads[I], 'breadth-sparse-sequence-advances-only-across-marked-prefix');
    Check(Queue.Ready[0] = FirstBytes[I], 'breadth-sparse-sequence-retires-only-completed-byte');
    Check(Queue.Ready[1] = SecondBytes[I], 'breadth-sparse-sequence-retains-out-of-order-future-bits');
  end;
  Mix(UInt64(Queue.Head));
end;

type
  TBreadthMeasure = class
    Count: Int64;
    Step: Double;
  end;
  TBreadthMetric = procedure(Source: TBreadthMeasure; Offset: ShortInt; out Value: Int64) of object;
  TBreadthNormalize = class
    Calls: Integer;
    procedure Quantity(Source: TBreadthMeasure; Offset: ShortInt; out Value: Int64);
    procedure Price(Source: TBreadthMeasure; Offset: ShortInt; out Value: Int64);
  end;

procedure TBreadthNormalize.Quantity(Source: TBreadthMeasure; Offset: ShortInt; out Value: Int64);
begin
  Inc(Calls);
  Value := Source.Count div 4 + Offset;
  Inc(Source.Count, 40);
end;

procedure TBreadthNormalize.Price(Source: TBreadthMeasure; Offset: ShortInt; out Value: Int64);
begin
  Inc(Calls, 10);
  Value := Source.Count + Trunc(Source.Step * 16) - Offset;
  Source.Step := Source.Step + 1.25;
end;

function BreadthComposeMetrics(Source: TBreadthMeasure; MeasureA, MeasureB: TBreadthMetric;
  Offset: ShortInt; out First, Second: Int64): Int64;
begin
  MeasureA(Source, Offset, First);
  MeasureB(Source, Offset, Second);
  If First < Second then
    Result := Second - First
  else
    Result := First - Second;
end;

procedure RunBreadthComposeMetrics;
var
  Subject: TBreadthMeasure;
  Normalizer: TBreadthNormalize;
  Results: array[0..1] of Int64;
  Answer: Int64;
begin
  Subject := TBreadthMeasure.Create;
  try
    Normalizer := TBreadthNormalize.Create;
    try
      Subject.Count := OpaqueI(9000000084);
      Subject.Step := OpaqueD(-3.125);
      Results[0] := -999;
      Results[1] := 999;
      Answer := BreadthComposeMetrics(Subject, Normalizer.Quantity, Normalizer.Price, ShortInt(OpaqueI(-11)),
        Results[0], Results[1]);
      Check((Results[0] = 2250000010) and (Results[1] = 9000000085), 'breadth-paired-metrics-share-source-and-split-results');
      Check(Answer = 6750000075, 'breadth-paired-metrics-compare-fresh-out-slots');
      Check((Subject.Count = 9000000124) and (Subject.Step = -1.875) and (Normalizer.Calls = 11),
        'breadth-paired-metrics-keep-both-effectful-invocations');
      Answer := BreadthComposeMetrics(Subject, Normalizer.Price, Normalizer.Quantity, ShortInt(OpaqueI(7)),
        Results[0], Results[1]);
      Check((Results[0] = 9000000087) and (Results[1] = 2250000038), 'breadth-paired-metrics-invert-callback-and-slot-order');
      Check((Answer = 6750000049) and (Subject.Count = 9000000164) and (Subject.Step = -0.625) and (Normalizer.Calls = 22),
        'breadth-paired-metrics-reverse-comparison-observes-modified-source');
      Mix(UInt64(Answer));
    finally
      Normalizer.Free;
    end;
  finally
    Subject.Free;
  end;
end;

type
  TBreadthMethodFrame = packed record
    Header: Byte;
    Active: Double;
    Pending: Double;
    Flags: Word;
  end;
  TBreadthAlterMeasure = procedure(var Number: Double; var Flags: Word; Step: Double);

procedure BreadthAlterMeasure(var Number: Double; var Flags: Word; Step: Double);
begin
  Number := Number * 2.0 + Step;
  Flags := Flags xor $A510;
end;

function BreadthReadAlteredMeasure(var Frame: TBreadthMethodFrame; var Number: Double;
  Change: TBreadthAlterMeasure): Double;
var
  Before: Double;
begin
  Before := Frame.Active;
  Change(Number, Frame.Flags, OpaqueD(1.25));
  Result := Frame.Active - Before;
end;

procedure RunBreadthAliasedMeasure;
var
  Frame: TBreadthMethodFrame;
  Difference: Double;
begin
  Frame.Header := $31;
  Frame.Active := OpaqueD(-3.875);
  Frame.Pending := OpaqueD(2.125);
  Frame.Flags := $5711;
  Difference := BreadthReadAlteredMeasure(Frame, Frame.Pending, BreadthAlterMeasure);
  Check((Difference = 0.0) and (Frame.Active = -3.875) and (Frame.Pending = 5.5),
    'breadth-indirect-var-write-distinct-packed-fp-field');
  Check(Frame.Flags = $F201, 'breadth-indirect-var-write-updates-neighbor-flags');
  Difference := BreadthReadAlteredMeasure(Frame, Frame.Active, BreadthAlterMeasure);
  Check((Difference = -2.625) and (Frame.Active = -6.5) and (Frame.Pending = 5.5),
    'breadth-indirect-var-write-reloads-aliased-packed-fp-field');
  Check((Frame.Header = $31) and (Frame.Flags = $5711), 'breadth-indirect-var-write-preserves-packed-header');
  Mix(DoubleBits(Difference));
end;

type
  TBreadthLevel = -17..23;
  TBreadthLevelItem = packed record
    Tag: Byte;
    Level: TBreadthLevel;
  end;
  TBreadthLevelTable = array[-2..0] of TBreadthLevelItem;

{$R+}
procedure BreadthSetLevel(var Levels: TBreadthLevelTable; Index, Value: Integer);
begin
  Levels[Index].Level := Value;
end;
{$R-}

procedure RunBreadthCheckedSubrangeStore;
const
  Indices: array[0..5] of Integer = (-2, -1, 0, -2, -1, 1);
  Values: array[0..5] of Integer = (-17, 23, 1, -18, 24, -2);
var
  Levels: TBreadthLevelTable;
  I, Traps: Integer;
begin
  for I := Low(Levels) to High(Levels) do begin
    Levels[I].Tag := Byte(70 + I);
    Levels[I].Level := 0;
  end;
  Traps := 0;
  for I := Low(Indices) to High(Indices) do
    try
      BreadthSetLevel(Levels, Integer(OpaqueI(Indices[I])), Integer(OpaqueI(Values[I])));
    except
      on ERangeError do Traps := Traps or (1 shl I);
    end;
  Check(Traps = $38, 'breadth-subrange-store-traps-on-bounds-and-both-narrowing-sides');
  Check((Levels[-2].Level = -17) and (Levels[-1].Level = 23) and (Levels[0].Level = 1),
    'breadth-subrange-store-traps-leave-old-values');
  Check((Levels[-2].Tag = 68) and (Levels[-1].Tag = 69) and (Levels[0].Tag = 70),
    'breadth-subrange-store-preserves-neighbor-tags');
  Mix(UInt64(Traps));
end;

procedure RunBreadthObservedStateForms;
begin
  RunBreadthSparseSequence;
  RunBreadthComposeMetrics;
  RunBreadthAliasedMeasure;
  RunBreadthCheckedSubrangeStore;
end;
