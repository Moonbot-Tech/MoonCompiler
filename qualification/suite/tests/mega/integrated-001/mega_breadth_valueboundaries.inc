{ Classify UTF-16 code units as ordinals. Several units share a low byte. }

function BreadthClassifyCodeUnit(Value: WideChar): Integer;
begin
  case Value of
    WideChar($0000): Result := 1;
    WideChar($0041)..WideChar($0043): Result := 2;
    WideChar($0140)..WideChar($0142): Result := 3;
    WideChar($D800)..WideChar($DBFF): Result := 4;
    WideChar($DC00)..WideChar($DFFF): Result := 5;
    WideChar($FF41), WideChar($FFFF): Result := 6;
  else
    Result := 0;
  end;
end;

procedure RunBreadthWideCaseKeys;
const
  Units: array[0..14] of Word = ($0000, $0040, $0041, $0043, $0044, $0141, $7641,
    $D7FF, $D800, $DBFF, $DC00, $DFFF, $E000, $FF41, $FFFF);
  Classes: array[0..14] of Integer = (1, 0, 2, 2, 0, 3, 0, 0, 4, 4, 5, 5, 0, 6, 6);
var
  I, Actual: Integer;
  Frame: UnicodeString;
  Cursor: PWideChar;
begin
  SetLength(Frame, Length(Units));
  for I := Low(Units) to High(Units) do
    Frame[I + 1] := WideChar(OpaqueU(Units[I]));
  Cursor := PWideChar(Frame);
  for I := Low(Classes) to High(Classes) do begin
    Actual := BreadthClassifyCodeUnit(Cursor^);
    Check(Actual = Classes[I], 'breadth-widecase-keeps-high-byte-and-range-endpoints');
    Mix(UInt64(Actual));
    Inc(Cursor);
  end;
end;

{ Variant assignment, operators, casts and clearing dispatch to a registered
  implementation; copying a scalar payload leaves the original value intact. }

type
  TBreadthNumberVariant = class(TCustomVariantType)
  public
    Additions: Integer;
    procedure Pack(out Dest: Variant; Amount: Int64);
    procedure Clear(var V: TVarData); override;
    procedure Copy(var Dest: TVarData; const Source: TVarData; const Indirect: Boolean); override;
    procedure CastTo(var Dest: TVarData; const Source: TVarData; const Target: TVarType); override;
    procedure BinaryOp(var Left: TVarData; const Right: TVarData; const Operation: TVarOp); override;
  end;

procedure TBreadthNumberVariant.Pack(out Dest: Variant; Amount: Int64);
begin
  TVarData(Dest).VType := VarType;
  TVarData(Dest).VInt64 := Amount;
end;

procedure TBreadthNumberVariant.Clear(var V: TVarData);
begin
  SimplisticClear(V);
end;

procedure TBreadthNumberVariant.Copy(var Dest: TVarData; const Source: TVarData; const Indirect: Boolean);
begin
  Dest := Source;
end;

procedure TBreadthNumberVariant.CastTo(var Dest: TVarData; const Source: TVarData; const Target: TVarType);
var
  Amount: Int64;
begin
  If Target <> varInt64 then
    RaiseCastError;
  Amount := Source.VInt64;
  VarDataClear(Dest);
  Dest.VType := varInt64;
  Dest.VInt64 := Amount;
end;

procedure TBreadthNumberVariant.BinaryOp(var Left: TVarData; const Right: TVarData; const Operation: TVarOp);
begin
  If (Operation <> opAdd) or (Right.VType <> VarType) then
    RaiseInvalidOp;
  Inc(Additions);
  Inc(Left.VInt64, Right.VInt64);
end;

procedure RunBreadthCustomVariant;
var
  Model: TBreadthNumberVariant;
  Left, Right, CopyOfLeft, Reply: Variant;
  Rejected: Boolean;
begin
  Model := TBreadthNumberVariant.Create;
  try
    Model.Pack(Left, OpaqueI(78000000059));
    Model.Pack(Right, OpaqueI(-33000000097));
    CopyOfLeft := Left;
    Reply := Left + Right;
    Check((VarType(Left) = Model.VarType) and (VarType(CopyOfLeft) = Model.VarType) and (VarType(Reply) = Model.VarType),
      'breadth-custom-variant-assignment-and-add-preserve-type-tag');
    Check((Int64(Reply) = 44999999962) and (Model.Additions = 1), 'breadth-custom-variant-add-and-cast-wide-result');
    Check((Int64(Left) = 78000000059) and (Int64(Right) = -33000000097), 'breadth-custom-variant-add-preserves-operands');
    Rejected := False;
    try
      Reply := Left * Right;
    except
      on EVariantInvalidOpError do Rejected := True;
    end;
    Check(Rejected, 'breadth-custom-variant-reports-unsupported-operation');
    VarClear(Left);
    Check(VarIsEmpty(Left) and (Int64(CopyOfLeft) = 78000000059), 'breadth-custom-variant-clear-keeps-detached-copy');
    Mix(UInt64(Int64(CopyOfLeft)));
  finally
    VarClear(Reply);
    VarClear(CopyOfLeft);
    VarClear(Right);
    VarClear(Left);
    Model.Free;
  end;
end;

procedure RunBreadthValueBoundaryForms;
begin
  RunBreadthWideCaseKeys;
  RunBreadthCustomVariant;
end;
