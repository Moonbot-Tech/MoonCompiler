unit semordinaleval;

{$IFDEF FPC}{$mode delphi}{$ENDIF}
{$INLINE ON}{$Q+}{$R-}

interface

const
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
function CheckedSum(U: UInt64; Delta: Integer): Int64; inline;
function CheckPrevious(U: UInt64; Delta: Integer): Int64; inline;

implementation

uses SysUtils;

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
