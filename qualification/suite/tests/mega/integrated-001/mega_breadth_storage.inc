{ A view cached before a mutation must still refer to the old allocation.
  The new view has a different length, while writes made before detaching are shared. }

type
  TBreadthSamples = array of SmallInt;
  PBreadthSample = ^SmallInt;

procedure BreadthDetachSamples(var Samples: TBreadthSamples; Tail: PBreadthSample; NewLength: Integer);
begin
  Tail^ := -1701;
  SetLength(Samples, NewLength);
  Samples[0] := 631;
  Samples[High(Samples)] := 503;
  Inc(Tail^, 91);
end;

procedure RunBreadthBorrowedArrayView;
var
  Samples, Anchor: TBreadthSamples;
  Tail: PBreadthSample;
begin
  SetLength(Samples, 3);
  Samples[0] := SmallInt(OpaqueI(73));
  Samples[1] := SmallInt(OpaqueI(-31));
  Samples[2] := SmallInt(OpaqueI(802));
  Anchor := Samples;
  Tail := @Anchor[High(Anchor)];
  BreadthDetachSamples(Samples, Tail, Integer(OpaqueI(5)));
  Check((Length(Anchor) = 3) and (Anchor[0] = 73) and (Anchor[2] = -1610),
    'breadth-borrowed-view-keeps-old-allocation-through-array-growth');
  Check((Length(Samples) = 5) and (Samples[0] = 631) and (Samples[1] = -31) and (Samples[2] = -1701),
    'breadth-array-growth-copies-snapshot-at-detach');
  Check((Samples[3] = 0) and (Samples[4] = 503), 'breadth-array-growth-clears-unassigned-new-cell');
  Mix(UInt64(Samples[4]));
end;

type
  TBreadthStampedText = packed record
    Prefix: Byte;
    Text: UnicodeString;
    Suffix: Word;
  end;

procedure BreadthRewriteText(var Item: TBreadthStampedText; Position, Count: Integer);
begin
  Delete(Item.Text, Position, Count);
  Insert(Item.Text[1], Item.Text, Position);
  SetLength(Item.Text, Length(Item.Text) + 1);
  Item.Text[Length(Item.Text)] := WideChar($03BB);
end;

procedure RunBreadthCountedTextEdit;
var
  Item: TBreadthStampedText;
  Shared: UnicodeString;
begin
  Item.Prefix := $B5;
  Item.Suffix := $8CD7;
  Item.Text := 'A' + WideChar(OpaqueI(0)) + 'BC' + WideChar(OpaqueI(0)) + 'D';
  Shared := Item.Text;
  BreadthRewriteText(Item, Integer(OpaqueI(3)), Integer(OpaqueI(2)));
  Check(Item.Text = 'A'#0'A'#0'D'#$03BB, 'breadth-packed-text-edit-keeps-embedded-nuls');
  Check(Shared = 'A'#0'BC'#0'D', 'breadth-packed-text-edit-leaves-shared-source-unchanged');
  Check((Item.Prefix = $B5) and (Item.Suffix = $8CD7), 'breadth-packed-text-edit-keeps-adjacent-fields');
  Mix(UInt64(Ord(Item.Text[Length(Item.Text)])));
end;

type
  TBreadthRowState = (brsQueued, brsKept, brsBlocked);
  TBreadthRowStates = set of TBreadthRowState;
  TBreadthRowFlags = packed record
    Marker: Byte;
    State: TBreadthRowState;
    Code: Int64;
  end;
  TBreadthRowTable = array[-2..1] of TBreadthRowFlags;

function BreadthReplaceSelectedCode(var Rows: TBreadthRowTable; const States: TBreadthRowStates;
  var SharedCode: Int64; Delta: SmallInt): Int64;
var
  Index: Integer;
  Before: Int64;
begin
  Result := 0;
  for Index := Low(Rows) to High(Rows) do
    If Rows[Index].State in States then begin
      Before := Rows[Index].Code;
      Inc(SharedCode, Delta);
      Rows[Index].Code := Rows[Index].Code + Index;
      Inc(Result, Rows[Index].Code - Before);
    end;
end;

procedure RunBreadthAliasedPackedScan;
var
  Rows: TBreadthRowTable;
  States: TBreadthRowStates;
  I: Integer;
  Change: Int64;
begin
  for I := Low(Rows) to High(Rows) do begin
    Rows[I].Marker := Byte($B2 + I);
    Rows[I].State := brsKept;
    Rows[I].Code := OpaqueI(401000000000 + I);
  end;
  Rows[0].State := brsBlocked;
  States := [TBreadthRowState(OpaqueI(Ord(brsKept)))];
  Change := BreadthReplaceSelectedCode(Rows, States, Rows[-1].Code, SmallInt(OpaqueI(-13)));
  Check(Change = -15, 'breadth-packed-scan-reloads-code-after-aliased-var-write');
  Check((Rows[-2].Code = 400999999996) and (Rows[-1].Code = 400999999959) and (Rows[1].Code = 401000000002),
    'breadth-packed-scan-updates-selected-rows-and-shared-field');
  Check((Rows[0].Code = 401000000000) and (Rows[0].State = brsBlocked) and (Rows[-1].Marker = $B1),
    'breadth-packed-scan-retains-skipped-row-and-adjacent-field');
  Mix(UInt64(Change));
end;

procedure BreadthReadPointerAfterWrite(var Receiver: Pointer; Replacement: Pointer; out Report: NativeUInt);
begin
  Receiver := Replacement;
  Report := NativeUInt(Receiver);
end;

procedure RunBreadthByteSizedPointerStep;
type
  TFrame = packed record
    StartTag: Byte;
    Data: array[0..2] of Word;
    EndTag: Byte;
  end;
  PWordCell = ^Word;
var
  Frame: TFrame;
  Cursor: Pointer;
  Address: NativeUInt;
begin
  Frame.StartTag := $A9;
  Frame.Data[0] := $143B;
  Frame.Data[1] := $718D;
  Frame.Data[2] := $B527;
  Frame.EndTag := $E2;
  Cursor := @Frame.StartTag;
  BreadthReadPointerAfterWrite(Cursor, Pointer(NativeUInt(Cursor) + NativeUInt(OpaqueU(3))), Address);
  PWordCell(Address)^ := $7059;
  Check((Cursor = @Frame.Data[1]) and (PWordCell(Cursor)^ = $7059), 'breadth-pointer-byte-step-retargets-unaligned-word');
  Check((Frame.Data[0] = $143B) and (Frame.Data[2] = $B527) and (Frame.StartTag = $A9) and (Frame.EndTag = $E2),
    'breadth-pointer-byte-step-write-preserves-neighbors');
  Mix(UInt64(PWordCell(Cursor)^));
end;

procedure RunBreadthStorageForms;
begin
  RunBreadthBorrowedArrayView;
  RunBreadthCountedTextEdit;
  RunBreadthAliasedPackedScan;
  RunBreadthByteSizedPointerStep;
end;
