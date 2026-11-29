{ A recoverable error in the derived destructor still leaves the inherited
  destructor, virtual FreeInstance and managed-field cleanup to run in order. }

type
  TBreadthRetiredLease = class(TInterfacedObject)
    class var Released: Integer;
    destructor Destroy; override;
  end;

  TBreadthRetiredBase = class
    Lease: IInterface;
    Seal: UnicodeString;
    class var Trace: Integer;
    destructor Destroy; override;
    procedure FreeInstance; override;
  end;

  TBreadthRetiredChild = class(TBreadthRetiredBase)
    Reject: Boolean;
    destructor Destroy; override;
  end;

destructor TBreadthRetiredLease.Destroy;
begin
  Inc(Released);
  inherited;
end;

destructor TBreadthRetiredBase.Destroy;
begin
  Trace := Trace * 10 + 2;
  inherited;
end;

procedure TBreadthRetiredBase.FreeInstance;
begin
  Check((Seal = 'seal'#$03BB) and (Lease <> nil) and (TBreadthRetiredLease.Released = 0),
    'breadth-freeinstance-sees-live-managed-fields');
  Trace := Trace * 10 + 3;
  inherited;
end;

destructor TBreadthRetiredChild.Destroy;
begin
  Trace := Trace * 10 + 1;
  try
    try
      If Reject then
        raise EAbort.Create('close rejected');
    except
      on E: EAbort do
        If E.Message = 'close rejected' then
          Trace := Trace * 10 + 4
        else
          raise;
    end;
  finally
    inherited;
  end;
end;

procedure RunBreadthRecoveringDestructor;
const
  Expected: array[0..1] of Integer = (123, 1423);
var
  Obj: TBreadthRetiredChild;
  Mode: Integer;
begin
  for Mode := Low(Expected) to High(Expected) do begin
    TBreadthRetiredLease.Released := 0;
    TBreadthRetiredBase.Trace := 0;
    Obj := TBreadthRetiredChild.Create;
    Obj.Lease := TBreadthRetiredLease.Create;
    Obj.Seal := 'seal' + WideChar(OpaqueI($03BB));
    Obj.Reject := OpaqueI(Mode) <> 0;
    Obj.Free;
    Check(ExceptObject = nil, 'breadth-recovering-destructor-clears-handled-error');
    Check(TBreadthRetiredBase.Trace = Expected[Mode], 'breadth-recovering-destructor-runs-ancestor-and-freeinstance-once');
    Check(TBreadthRetiredLease.Released = 1, 'breadth-recovering-destructor-releases-owned-interface-once');
    Mix(UInt64(TBreadthRetiredBase.Trace));
  end;
end;

{ Variant axes retain their order and contents when converted to a dynamic array. }

type
  TBreadthMatrixRow = array of Integer;
  TBreadthMatrix = array of TBreadthMatrixRow;

procedure RunBreadthVariantMatrix;
const
  Expected: array[0..1, 0..2] of Integer = ((2147483629, -570000031, 17), (-13, 610000057, -2147483609));
var
  Wire, Snapshot: Variant;
  Decoded: TBreadthMatrix;
  Row, Col: Integer;
begin
  Wire := VarArrayCreate([0, 1, 0, 2], varInteger);
  for Row := 0 to 1 do
    for Col := 0 to 2 do
      Wire[Row, Col] := Integer(OpaqueI(Expected[Row, Col]));

  DynArrayFromVariant(Pointer(Decoded), Wire, TypeInfo(TBreadthMatrix));
  Check((Length(Decoded) = 2) and (Length(Decoded[0]) = 3) and (Length(Decoded[1]) = 3),
    'breadth-variant-matrix-decodes-both-bounds-without-swapping-axes');
  for Row := 0 to 1 do
    for Col := 0 to 2 do
      Check(Decoded[Row][Col] = Expected[Row, Col], 'breadth-variant-matrix-decodes-exact-signed-cells');

  DynArrayToVariant(Snapshot, Pointer(Decoded), TypeInfo(TBreadthMatrix));
  Check((VarArrayDimCount(Snapshot) = 2) and (VarArrayLowBound(Snapshot, 1) = 0) and (VarArrayHighBound(Snapshot, 1) = 1)
    and (VarArrayLowBound(Snapshot, 2) = 0) and (VarArrayHighBound(Snapshot, 2) = 2),
    'breadth-variant-matrix-encodes-rectangular-dimensions');
  Check(VarType(Snapshot) = (varArray or varInteger), 'breadth-variant-matrix-encodes-integer-element-type');
  Decoded[1][2] := -777;
  Wire[0, 0] := 91;
  for Row := 0 to 1 do
    for Col := 0 to 2 do
      Check(Integer(Snapshot[Row, Col]) = Expected[Row, Col], 'breadth-variant-matrix-encoded-snapshot-owns-cells');
  Mix(UInt64(Int64(Integer(Snapshot[1, 2]))));
end;

procedure RunBreadthObjectAndArrayForms;
begin
  RunBreadthRecoveringDestructor;
  RunBreadthVariantMatrix;
end;
