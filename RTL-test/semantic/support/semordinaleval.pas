unit semordinaleval;

{$IFDEF FPC}{$mode delphi}{$ENDIF}
{$INLINE ON}{$Q+}{$R-}

interface

var
  Calls: Integer;

function Fail: Integer;
function CheckedSum(U: UInt64; Delta: Integer): Int64; inline;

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

end.
