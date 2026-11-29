program dynarray_variant_wordbool_width;

{$APPTYPE CONSOLE}
{$ifdef FPC}{$mode delphi}{$endif}
{$B-}

uses
  SysUtils, Variants;

type
  TWordFlags = array of WordBool;
  TFlagMatrix = array of TWordFlags;
  TFlagCube = array of TFlagMatrix;

var
  Failed: Boolean;

procedure Check(Condition: Boolean; const Name: string);
begin
  If Condition then
    Exit;
  Failed := True;
  WriteLn('FAIL ', Name);
end;

function CheckBounds(const Wire: Variant; const Sizes: array of Integer; const Name: string): Boolean;
var
  I: Integer;
begin
  Result := (VarType(Wire) = (varArray or varBoolean)) and (VarArrayDimCount(Wire) = Length(Sizes));
  If Result then
    for I := Low(Sizes) to High(Sizes) do
      Result := Result and (VarArrayLowBound(Wire, I + 1) = 0) and (VarArrayHighBound(Wire, I + 1) = Sizes[I] - 1);
  Check(Result, Name);
end;

type
  TFlagTest = class
    class procedure RoundTrip<T>(const Name: string; const TrueValue: T; Noncanonical: Boolean); static;
    {$ifdef FPC}
    class procedure RejectEncode<T>(const Name: string); static;
    {$endif}
  end;

class procedure TFlagTest.RoundTrip<T>(const Name: string; const TrueValue: T; Noncanonical: Boolean);
type
  TFlags = array of T;
var
  Flags: TFlags;
  Wire: Variant;
  FalseBits: UInt64;
begin
  SetLength(Flags, 3);
  Flags[0] := TrueValue;
  If Noncanonical then
    PByte(NativeUInt(@Flags[1]) + NativeUInt(SizeOf(T) - 1))^ := $80
  else
    Flags[1] := TrueValue;

  DynArrayToVariant(Wire, Pointer(Flags), TypeInfo(TFlags));
  If not CheckBounds(Wire, [3], Name + ' vector bounds') then
    Exit;
  Check(Boolean(Wire[0]), Name + ' encodes canonical True');
  Check(Boolean(Wire[1]), Name + ' encodes second True');
  Check(not Boolean(Wire[2]), Name + ' encodes False');

  Wire[0] := True;
  Wire[1] := False;
  Wire[2] := True;
  { Dirty every byte of the existing destination so partial writes are visible. }
  FillChar(Flags[0], Length(Flags) * SizeOf(T), $A5);
  DynArrayFromVariant(Pointer(Flags), Wire, TypeInfo(TFlags));
  If Length(Flags) <> 3 then begin
    Check(False, Name + ' decoded vector length');
    Exit;
  end;
  FalseBits := 0;
  Check(CompareMem(@Flags[0], @TrueValue, SizeOf(T)), Name + ' writes all bytes of first True');
  Check(CompareMem(@Flags[1], @FalseBits, SizeOf(T)), Name + ' clears all bytes of False');
  Check(CompareMem(@Flags[2], @TrueValue, SizeOf(T)), Name + ' writes all bytes of last True');
end;

{$ifdef FPC}
class procedure TFlagTest.RejectEncode<T>(const Name: string);
type
  TFlags = array of T;
var
  Flags: TFlags;
  Wire: Variant;
  Rejected: Boolean;
begin
  SetLength(Flags, 1);
  Rejected := False;
  try
    DynArrayToVariant(Wire, Pointer(Flags), TypeInfo(TFlags));
  except
    on EVariantArrayCreateError do Rejected := True;
  end;
  Check(Rejected, Name + ' rejects encoding an unsupported element type');
end;
{$endif}

procedure CheckVariantElements;
var
  Flags: TWordFlags;
  Wire: Variant;
begin
  Wire := VarArrayOf([False, Integer(0), Integer(17)]);
  DynArrayFromVariant(Pointer(Flags), Wire, TypeInfo(TWordFlags));
  Check((Length(Flags) = 3) and not Flags[0] and not Flags[1] and Flags[2],
    'Variant elements convert by their individual types');
end;

procedure CheckMatrix;
const
  Encoded: array[0..1, 0..2] of Boolean = ((True, False, False), (False, True, True));
  Decoded: array[0..1, 0..2] of Boolean = ((False, True, True), (True, True, False));
var
  Flags: TFlagMatrix;
  Wire: Variant;
  Row, Col: Integer;
  Expected: WordBool;
begin
  SetLength(Flags, 2, 3);
  for Row := 0 to 1 do
    for Col := 0 to 2 do
      If Encoded[Row, Col] then
        PWord(@Flags[Row][Col])^ := $0100;
  DynArrayToVariant(Wire, Pointer(Flags), TypeInfo(TFlagMatrix));
  If not CheckBounds(Wire, [2, 3], 'WordBool matrix bounds') then
    Exit;
  for Row := 0 to 1 do
    for Col := 0 to 2 do begin
      Check(Boolean(Wire[Row, Col]) = Encoded[Row, Col], 'WordBool matrix encodes cells in axis order');
      Wire[Row, Col] := Decoded[Row, Col];
      PWord(@Flags[Row][Col])^ := $A5A5;
    end;

  DynArrayFromVariant(Pointer(Flags), Wire, TypeInfo(TFlagMatrix));
  If (Length(Flags) <> 2) or (Length(Flags[0]) <> 3) or (Length(Flags[1]) <> 3) then begin
    Check(False, 'WordBool decoded matrix dimensions');
    Exit;
  end;
  for Row := 0 to 1 do
    for Col := 0 to 2 do begin
      Expected := Decoded[Row, Col];
      Check(PWord(@Flags[Row][Col])^ = PWord(@Expected)^, 'WordBool matrix overwrites whole cells in axis order');
    end;
end;

procedure CheckEmptyShapes;
var
  Vector: TWordFlags;
  Matrix: TFlagMatrix;
  Wire: Variant;
begin
  DynArrayToVariant(Wire, Pointer(Vector), TypeInfo(TWordFlags));
  If CheckBounds(Wire, [0], 'empty WordBool vector bounds') then begin
    SetLength(Vector, 1);
    DynArrayFromVariant(Pointer(Vector), Wire, TypeInfo(TWordFlags));
    Check(Length(Vector) = 0, 'empty WordBool vector replaces populated destination');
  end;

  SetLength(Matrix, 2, 0);
  DynArrayToVariant(Wire, Pointer(Matrix), TypeInfo(TFlagMatrix));
  If CheckBounds(Wire, [2, 0], 'two empty WordBool rows retain both axes') then begin
    SetLength(Matrix, 1, 1);
    DynArrayFromVariant(Pointer(Matrix), Wire, TypeInfo(TFlagMatrix));
    Check((Length(Matrix) = 2) and (Length(Matrix[0]) = 0) and (Length(Matrix[1]) = 0),
      'WordBool matrix decodes two empty rows');
  end;

  Matrix := nil;
  DynArrayToVariant(Wire, Pointer(Matrix), TypeInfo(TFlagMatrix));
  If CheckBounds(Wire, [0, 0], 'empty WordBool matrix retains its rank') then begin
    SetLength(Matrix, 1, 1);
    DynArrayFromVariant(Pointer(Matrix), Wire, TypeInfo(TFlagMatrix));
    Check(Length(Matrix) = 0, 'empty WordBool matrix replaces populated destination');
  end;
end;

procedure CheckEmptyCube(Planes, Rows: Integer; const Name: string);
var
  Cube: TFlagCube;
  Plane: TFlagMatrix;
  Row: TWordFlags;
  Wire: Variant;
begin
  SetLength(Cube, Planes, Rows, 0);
  DynArrayToVariant(Wire, Pointer(Cube), TypeInfo(TFlagCube));
  If not CheckBounds(Wire, [Planes, Rows, 0], Name + ' retains rank and bounds') then
    Exit;
  SetLength(Cube, 1, 1, 1);
  DynArrayFromVariant(Pointer(Cube), Wire, TypeInfo(TFlagCube));
  Check(Length(Cube) = Planes, Name + ' decodes plane count');
  for Plane in Cube do begin
    Check(Length(Plane) = Rows, Name + ' decodes row count');
    for Row in Plane do
      Check(Length(Row) = 0, Name + ' decodes empty rows');
  end;
end;

procedure CheckRaggedShapes;
var
  Matrix: TFlagMatrix;
  Cube: TFlagCube;
  Wire: Variant;
begin
  SetLength(Matrix, 3, 2);
  SetLength(Matrix[2], 1);
  Wire := 91;
  DynArrayToVariant(Wire, Pointer(Matrix), TypeInfo(TFlagMatrix));
  Check(VarIsEmpty(Wire), 'ragged last WordBool row clears destination');

  SetLength(Cube, 2, 2, 2);
  PWord(@Cube[1][0][1])^ := $0100;
  DynArrayToVariant(Wire, Pointer(Cube), TypeInfo(TFlagCube));
  If CheckBounds(Wire, [2, 2, 2], 'rectangular WordBool cube bounds') then
    Check(Boolean(Wire[1, 0, 1]) and not Boolean(Wire[0, 1, 0]), 'rectangular WordBool cube preserves cell coordinates');

  {$ifdef FPC}
  SetLength(Cube[1][0], 3);
  SetLength(Cube[1][1], 3);
  Wire := 91;
  DynArrayToVariant(Wire, Pointer(Cube), TypeInfo(TFlagCube));
  Check(VarIsEmpty(Wire), 'locally rectangular WordBool branches disagree on row length');

  SetLength(Cube[1][0], 2);
  Wire := 91;
  DynArrayToVariant(Wire, Pointer(Cube), TypeInfo(TFlagCube));
  Check(VarIsEmpty(Wire), 'ragged last row of later WordBool branch clears destination');
  {$endif}
end;

begin
  TFlagTest.RoundTrip<WordBool>('WordBool', True, True);
  CheckMatrix;
  CheckVariantElements;
  {$ifdef FPC}
  TFlagTest.RoundTrip<Boolean>('Boolean', True, False);
  TFlagTest.RoundTrip<ByteBool>('ByteBool', True, True);
  TFlagTest.RejectEncode<LongBool>('LongBool');
  {$if declared(Boolean16)}
  TFlagTest.RoundTrip<Boolean16>('Boolean16', True, False);
  {$ifend}
  {$if declared(Boolean32)}
  TFlagTest.RoundTrip<Boolean32>('Boolean32', True, False);
  {$ifend}
  {$if declared(Boolean64)}
  TFlagTest.RoundTrip<Boolean64>('Boolean64', True, False);
  {$ifend}
  {$if declared(QWordBool)}
  TFlagTest.RejectEncode<QWordBool>('QWordBool');
  {$ifend}
  {$endif}
  CheckEmptyShapes;
  CheckEmptyCube(0, 0, 'empty WordBool cube');
  CheckEmptyCube(2, 0, 'WordBool cube with empty planes');
  CheckEmptyCube(2, 2, 'WordBool cube with empty rows');
  CheckRaggedShapes;
  If Failed then
    Halt(1);
  WriteLn('DYNARRAY_VARIANT_BOOLEAN_OK');
end.
