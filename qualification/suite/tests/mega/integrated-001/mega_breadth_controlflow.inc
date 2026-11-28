{ Calls with side effects define the bounds once, including for empty loops. }

procedure RunBreadthEvaluatedBounds;
var
  First, Last, FirstCalls, LastCalls, Trace, Index: Integer;

  function StartAt: Integer;
  begin
    Inc(FirstCalls);
    Result := First;
  end;

  function StopAt: Integer;
  begin
    Inc(LastCalls);
    Result := Last;
  end;

begin
  First := Integer(OpaqueI(2));
  Last := Integer(OpaqueI(4));
  FirstCalls := 0;
  LastCalls := 0;
  Trace := 0;
  for Index := StartAt to StopAt do begin
    Trace := Trace * 10 + Index;
    Last := 1;
  end;
  Check(Trace = 234, 'breadth-for-keeps-original-upper-bound');
  Check((FirstCalls = 1) and (LastCalls = 1), 'breadth-for-evaluates-each-bound-once');
  for Index := StartAt to StopAt do
    Trace := -1;
  Check((Trace = 234) and (FirstCalls = 2) and (LastCalls = 2), 'breadth-empty-for-evaluates-bounds');

  First := 6;
  Last := 4;
  Trace := 0;
  for Index := StartAt downto StopAt do begin
    Trace := Trace * 10 + Index;
    Last := 9;
  end;
  Check(Trace = 654, 'breadth-downto-keeps-original-lower-bound');
  Check((FirstCalls = 3) and (LastCalls = 3), 'breadth-downto-evaluates-each-bound-once');
  for Index := StartAt downto StopAt do
    Trace := -1;
  Check((Trace = 654) and (FirstCalls = 4) and (LastCalls = 4), 'breadth-empty-downto-evaluates-bounds');
  Mix(UInt64(Trace));
end;

type
  TBreadthWithSlot = packed record
    Tag: Byte;
    Code: Int64;
  end;
  PBreadthWithSlot = ^TBreadthWithSlot;

procedure RunBreadthNestedWith;
var
  Entries: array[-1..0] of TBreadthWithSlot;
  Position, Resolves: Integer;

  function SelectSlot: PBreadthWithSlot;
  begin
    Inc(Resolves);
    Result := @Entries[Position];
  end;

begin
  Entries[-1].Tag := 18;
  Entries[-1].Code := OpaqueI(46000000019);
  Entries[0].Tag := 23;
  Entries[0].Code := OpaqueI(-33000000071);
  Position := -1;
  Resolves := 0;
  with SelectSlot^ do begin
    Position := 0;
    Inc(Code, Tag);
    with SelectSlot^ do begin
      Dec(Code, Tag);
      Tag := 84;
    end;
    Inc(Code, Tag);
  end;
  Check(Resolves = 2, 'breadth-with-evaluates-each-receiver-once');
  Check((Entries[-1].Tag = 18) and (Entries[-1].Code = 46000000055), 'breadth-with-restores-outer-packed-receiver');
  Check((Entries[0].Tag = 84) and (Entries[0].Code = -33000000094), 'breadth-with-inner-receiver-shadows-fields');
  Mix(UInt64(Entries[-1].Code));
end;

function BreadthHandlerResult(Mode: Integer; var Trace: AnsiString): UnicodeString;
begin
  Result := 'seed';
  try
    try
      case Mode of
        1: raise ERangeError.Create('range');
        2: raise EAbort.Create('cancel');
      end;
      Exit('short');
    except
      on E: ERangeError do begin
        Trace := Trace + 'r';
        Exit(UnicodeString(E.Message));
      end;
      else begin
        Trace := Trace + 'e';
        raise;
      end;
    end;
  finally
    Trace := Trace + 'f';
    Result := Result + '!';
  end;
end;

procedure RunBreadthHandlerResult;
var
  Trace: AnsiString;
  Value: UnicodeString;
begin
  Trace := '';
  Value := BreadthHandlerResult(Integer(OpaqueI(0)), Trace);
  Check((Trace = 'f') and (Value = 'short!'), 'breadth-handler-finally-edits-normal-return-value');
  Trace := '';
  Value := BreadthHandlerResult(Integer(OpaqueI(1)), Trace);
  Check((Trace = 'rf') and (Value = 'range!'), 'breadth-handler-finally-edits-handled-return-value');
  Trace := '';
  try
    { A throwing RHS cannot reach the concatenation or its assignment. }
    Value := '[' + BreadthHandlerResult(Integer(OpaqueI(2)), Trace) + ']';
  except
    on E: EAbort do Trace := Trace + AnsiString(E.Message);
  end;
  Check((Trace = 'efcancel') and (Value = 'range!'), 'breadth-handler-reraise-keeps-assignment-unreached');
  Mix(UInt64(Length(Trace)));
end;

procedure BreadthVisitOnJump(Mode: Integer; out Trace: AnsiString);
var
  Index: Integer;
begin
  for Index := 1 to 4 do begin
    try
      Trace := Trace + AnsiChar(Ord('0') + Index);
      try
        If Index = 2 then
          Continue;
        If (Index = 3) and (Mode = 1) then
          Break;
        If (Index = 3) and (Mode = 2) then
          Exit;
        Trace := Trace + 'x';
      finally
        Trace := Trace + 'i';
      end;
    finally
      Trace := Trace + 'o';
    end;
  end;
  Trace := Trace + 'n';
end;

procedure RunBreadthLoopUnwind;
var
  Trace: AnsiString;
begin
  BreadthVisitOnJump(Integer(OpaqueI(0)), Trace);
  Check(Trace = '1xio2io3xio4xion', 'breadth-continue-runs-two-cleanups-before-next-iteration');
  BreadthVisitOnJump(Integer(OpaqueI(1)), Trace);
  Check(Trace = '1xio2io3ion', 'breadth-break-runs-two-cleanups-before-loop-successor');
  BreadthVisitOnJump(Integer(OpaqueI(2)), Trace);
  Check(Trace = '1xio2io3io', 'breadth-exit-runs-two-cleanups-before-return');
  Mix(UInt64(Length(Trace)));
end;

procedure RunBreadthControlFlowForms;
begin
  RunBreadthEvaluatedBounds;
  RunBreadthNestedWith;
  RunBreadthHandlerResult;
  RunBreadthLoopUnwind;
end;
