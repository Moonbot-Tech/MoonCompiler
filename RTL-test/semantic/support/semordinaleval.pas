unit semordinaleval;

{$IFDEF FPC}{$mode delphi}{$ENDIF}
{$INLINE ON}{$Q+}{$R-}

interface

type
  TTick = type UInt64;
  TTickSource = record
    Value: TTick;
    function ReadTick: TTick; inline;
    property Direct: TTick read Value;
    property Current: TTick read ReadTick;
  end;

const
  StoredOrdinal = Ord(High(NativeUInt));
  ClearLow = not 1;
  WideClearLow = not Int64(1);
  UnsignedClearLow = not Cardinal(1);
  LowBit = Abs(-1);
  SignBit = Abs(Low(SmallInt));
  ShiftedBit = Cardinal(1) shl 15;
  PromotedBit = +32768;

var
  Calls: Integer;

function Fail: Integer;
function FetchTick(T: TTick): TTick;
function CheckedSum(U: UInt64; Delta: Integer): Int64; inline;
function CheckPrevious(U: UInt64; Delta: Integer): Int64; inline;

implementation

uses SysUtils;

function TTickSource.ReadTick: TTick;
begin
  Inc(Calls);
  Result := Value;
end;

function FetchTick(T: TTick): TTick;
begin
  Inc(Calls);
  Result := T;
end;

function Fail: Integer;
begin
  Inc(Calls);
  raise EArgumentException.Create('operand');
end;

function CheckedSum(U: UInt64; Delta: Integer): Int64;
begin
  Result := Int64((U + Delta) + Fail);
end;

function CheckPrevious(U: UInt64; Delta: Integer): Int64;
begin
  Result := Pred((U + Delta) div 1);
end;

end.
