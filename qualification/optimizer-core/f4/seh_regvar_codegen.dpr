program seh_regvar_codegen;

{$mode unleashed}
{$Q-}{$R-}

var
  Guard: Integer;

type
  TRangeEnumerator = class
  private
    FCurrent, FLast: Integer;
  public
    constructor Create(ALast: Integer);
    function MoveNext: Boolean;
    property Current: Integer read FCurrent;
  end;

  TRange = record
    Last: Integer;
    function GetEnumerator: TRangeEnumerator;
  end;

constructor TRangeEnumerator.Create(ALast: Integer);
begin
  inherited Create;
  FCurrent := 0;
  FLast := ALast;
end;

function TRangeEnumerator.MoveNext: Boolean;
begin
  Inc(FCurrent);
  Result := FCurrent <= FLast;
end;

function TRange.GetEnumerator: TRangeEnumerator;
begin
  Result := TRangeEnumerator.Create(Last);
end;

procedure Finish; noinline;
begin
  Guard := Guard * 10 + 1;
end;

function FinishAtReturn(X: Integer): Integer; noinline;
begin
  If X < 0 then begin
    try
      Exit(-X);
    finally
      Finish;
    end;
  end else begin
    try
      try
        If X = 0 then Exit(7);
        { CSE can leave a temp lifetime marker after the protected block. }
        Result := (X + 1) * (X + 1);
      finally
        Finish;
      end;
    finally
      Finish;
    end;
  end;
end;

function FinishBeforeMoreWork(X: Integer): Integer; noinline;
begin
  try
    If X = 0 then Exit(7);
  finally
    Finish;
  end;
  Result := X + 10;
end;

function ScanWithIrrelevantTry(const Data: RawByteString): QWord; noinline;
var
  I: Integer;
  Sum: QWord;
begin
  try
    If Guard < 0 then
      Guard := 0;
  except
    Guard := -1;
  end;
  Sum := 0;
  for I := 1 to Length(Data) do
    Inc(Sum, Byte(Data[I]));
  Result := Sum;
end;

function ScanGeneratedCleanup(Limit: Integer): QWord; noinline;
var
  Range: TRange;
  Value: Integer;
  Sum: QWord;
begin
  Range.Last := Limit;
  Sum := 17;
  for Value in Range do
    Inc(Sum, QWord(Value * 3));
  Result := Sum;
end;

var
  Data: RawByteString;
  I: Integer;
begin
  If (FinishAtReturn(-3) <> 3) or (FinishAtReturn(0) <> 7) or
     (FinishAtReturn(4) <> 25) or (Guard <> 11111) then Halt(1);
  If (FinishBeforeMoreWork(0) <> 7) or (FinishBeforeMoreWork(2) <> 12) or
     (Guard <> 1111111) then Halt(2);
  SetLength(Data, 4096);
  for I := 1 to Length(Data) do
    Data[I] := AnsiChar(I);
  WriteLn('SEHREGVAR-CODEGEN:',
    ScanWithIrrelevantTry(Data) + ScanGeneratedCleanup(100));
end.
