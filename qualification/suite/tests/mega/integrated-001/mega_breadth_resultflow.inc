{ Complete and short-circuit evaluation are properties of the expression,
  including when it is inlined into a caller with the opposite switch. }

function BreadthVisitGuard(var Calls: Integer; Allowed: Boolean): Boolean;
begin
  Inc(Calls);
  Result := Allowed;
end;

{$B+}
function BreadthEagerGuard(Enabled, Allowed: Boolean; var Calls: Integer): Boolean; inline;
begin
  Result := Enabled and BreadthVisitGuard(Calls, Allowed);
end;
{$B-}

function BreadthLazyGuard(Enabled, Allowed: Boolean; var Calls: Integer): Boolean; inline;
begin
  Result := Enabled and BreadthVisitGuard(Calls, Allowed);
end;

{$B+}
function BreadthInvokeLazyGuard(Enabled, Allowed: Boolean; var Calls: Integer): Boolean;
begin
  Result := BreadthLazyGuard(Enabled, Allowed, Calls);
end;
{$B-}

procedure RunBreadthInlineEvaluationMode;
const
  Expected: array[0..3] of Boolean = (False, False, False, True);
var
  Enabled, Allowed, Actual: Boolean;
  I, EagerCalls, LazyCalls: Integer;
begin
  EagerCalls := 0;
  LazyCalls := 0;
  for I := Low(Expected) to High(Expected) do begin
    Enabled := OpaqueI(I) >= 2;
    Allowed := Odd(OpaqueI(I));
    Actual := BreadthEagerGuard(Enabled, Allowed, EagerCalls);
    Check(Actual = Expected[I], 'breadth-inline-eager-guard-result');
    Actual := BreadthInvokeLazyGuard(Enabled, Allowed, LazyCalls);
    Check(Actual = Expected[I], 'breadth-inline-lazy-guard-result');
  end;
  Check(EagerCalls = 4, 'breadth-inline-eager-guard-keeps-operand-side-effects');
  Check(LazyCalls = 2, 'breadth-inline-lazy-guard-skips-operand-side-effects');
  Mix(UInt64(EagerCalls * 10 + LazyCalls));
end;

type
  TBreadthShiftPacket = record
    WordValue: Word;
    WideValue: UInt64;
    LeftClears, RightClears: Integer;
  end;

function BreadthShiftAndClassify(var Packet: TBreadthShiftPacket; Count: Byte): Integer;
begin
  Packet.WordValue := Word(Packet.WordValue shl Count);
  If Packet.WordValue = 0 then
    Inc(Packet.LeftClears);
  Packet.WideValue := Packet.WideValue shr Count;
  Result := Ord(Packet.WideValue = 0);
  Inc(Packet.RightClears, Result);
end;

procedure RunBreadthShiftResultPaths;
const
  WordInputs: array[0..4] of Word = (0, $B001, $8000, $1000, 1);
  WideInputs: array[0..4] of UInt64 = (UInt64($8000000000000000), 0, 1, 15, 64);
  Counts: array[0..4] of Byte = (0, 0, 1, 4, 15);
  WordResults: array[0..4] of Word = (0, $B001, 0, 0, $8000);
  WideResults: array[0..4] of UInt64 = (UInt64($8000000000000000), 0, 0, 0, 0);
  RightBits: array[0..4] of Integer = (0, 1, 1, 1, 1);
var
  Packet: TBreadthShiftPacket;
  I, Right: Integer;
begin
  Packet.LeftClears := 0;
  Packet.RightClears := 0;
  for I := Low(Counts) to High(Counts) do begin
    Packet.WordValue := Word(OpaqueU(WordInputs[I]));
    Packet.WideValue := OpaqueU(WideInputs[I]);
    Right := BreadthShiftAndClassify(Packet, Byte(OpaqueU(Counts[I])));
    Check((Packet.WordValue = WordResults[I]) and (Packet.WideValue = WideResults[I]),
      'breadth-variable-shift-keeps-exact-stored-results');
    Check(Right = RightBits[I], 'breadth-variable-shift-materializes-test-including-zero-count');
  end;
  Check((Packet.LeftClears = 3) and (Packet.RightClears = 4), 'breadth-variable-shift-branches-on-shifted-value');
  Mix(UInt64(Packet.LeftClears * 10 + Packet.RightClears));
end;

type
  TBreadthReportCell = record
    Data: Int64;
    Note: UnicodeString;
  end;

  TBreadthReportShelf = class
  private
    FReport: TBreadthReportCell;
    procedure Publish(const Value: TBreadthReportCell);
  public
    Attempts, Published: Integer;
    function Compute(var Attempts: Integer; Reject: Boolean): TBreadthReportCell;
    property Current: TBreadthReportCell read FReport write Publish;
  end;

procedure TBreadthReportShelf.Publish(const Value: TBreadthReportCell);
begin
  FReport := Value;
  Inc(Published);
end;

function TBreadthReportShelf.Compute(var Attempts: Integer; Reject: Boolean): TBreadthReportCell;
begin
  Inc(Attempts);
  Result.Note := FReport.Note + '/edit';
  If Reject then
    raise EAbort.Create('reject report');
  Result.Data := FReport.Data + Attempts;
end;

procedure RunBreadthPropertyPublication;
var
  Shelf: TBreadthReportShelf;
  Original: TBreadthReportCell;
  Reject, Caught: Boolean;
begin
  Shelf := TBreadthReportShelf.Create;
  try
    Original.Data := OpaqueI(65000000013);
    Original.Note := 'draft' + WideChar(OpaqueI($03BB));
    Shelf.Current := Original;
    Reject := OpaqueI(1) <> 0;
    Caught := False;
    try
      Shelf.Current := Shelf.Compute(Shelf.Attempts, Reject);
    except
      on E: EAbort do Caught := E.Message = 'reject report';
    end;
    Check(Caught and (Shelf.Attempts = 1) and (Shelf.Published = 1),
      'breadth-managed-property-rhs-fault-skips-setter-keeps-side-effects');
    Check((Shelf.Current.Data = 65000000013) and (Shelf.Current.Note = 'draft'#$03BB),
      'breadth-managed-property-rhs-fault-keeps-previously-published-value');
    Shelf.Current := Shelf.Compute(Shelf.Attempts, not Reject);
    Check((Shelf.Attempts = 2) and (Shelf.Published = 2) and (Shelf.Current.Data = 65000000015)
      and (Shelf.Current.Note = 'draft'#$03BB'/edit') and (Original.Note = 'draft'#$03BB),
      'breadth-managed-property-rhs-success-publishes-one-complete-value');
    Mix(UInt64(Shelf.Current.Data));
  finally
    Shelf.Free;
  end;
end;

{ The checked assignment comes from an inlined compiled unit, in a caller
  with range checks disabled. The preceding out assignment still executes. }

procedure RunBreadthImportedRangeCheck;
var
  Capacity, Prior: SmallInt;
  Trapped: Boolean;
begin
  Capacity := SmallInt(OpaqueI(117));
  Prior := -91;
  Trapped := False;
  try
    BreadthReserveUnitCapacity(Capacity, Integer(OpaqueI(32768)), Prior);
  except
    on ERangeError do Trapped := True;
  end;
  Check(Trapped, 'breadth-imported-inline-retains-range-check');
  Check((Prior = 117) and (Capacity = 117), 'breadth-imported-inline-range-error-preserves-prior-write');
  BreadthReserveUnitCapacity(Capacity, Integer(OpaqueI(-32768)), Prior);
  Check((Prior = 117) and (Capacity = -32768), 'breadth-imported-inline-range-check-allows-representable-edge');
  Mix(UInt64(Int64(Capacity)));
end;

function BreadthAdvanceOpenViews(var Whole, Prefix: array of Integer; Delta: Integer): Int64;
var
  I: Integer;
begin
  Result := 0;
  for I := Low(Prefix) to High(Prefix) do begin
    Inc(Whole[I], Delta + I);
    Result := Result * 10 + Prefix[I];
    Prefix[I] := Prefix[I] + I;
  end;
  Inc(Whole[High(Whole)], High(Prefix) - High(Whole));
end;

procedure RunBreadthSharedOpenViews;
var
  Whole: array[-4..-1] of Integer;
  Separate: array[7..8] of Integer;
  Snapshot: Int64;
begin
  Whole[-4] := Integer(OpaqueI(31));
  Whole[-3] := 43;
  Whole[-2] := 59;
  Whole[-1] := 71;
  Separate[7] := 7;
  Separate[8] := -11;
  Snapshot := BreadthAdvanceOpenViews(Whole, Separate, Integer(OpaqueI(9)));
  Check((Snapshot = 59) and (Separate[7] = 7) and (Separate[8] = -10),
    'breadth-distinct-open-views-read-and-write-only-own-cells');
  Check((Whole[-4] = 40) and (Whole[-3] = 53) and (Whole[-2] = 59) and (Whole[-1] = 69),
    'breadth-distinct-open-views-use-separate-array-bounds');
  Snapshot := BreadthAdvanceOpenViews(Whole, Slice(Whole, Integer(OpaqueI(3))), Integer(OpaqueI(-8)));
  Check(Snapshot = 3713, 'breadth-overlapping-open-views-reload-each-updated-cell');
  Check((Whole[-4] = 32) and (Whole[-3] = 47) and (Whole[-2] = 55) and (Whole[-1] = 68),
    'breadth-overlapping-open-views-keep-both-writes-and-distinct-lengths');
  Mix(UInt64(Snapshot));
end;

procedure RunBreadthResultFlowForms;
begin
  RunBreadthInlineEvaluationMode;
  RunBreadthShiftResultPaths;
  RunBreadthPropertyPublication;
  RunBreadthImportedRangeCheck;
  RunBreadthSharedOpenViews;
end;
