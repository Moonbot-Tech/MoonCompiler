program BoundChangesStart;
{$mode delphi}{$Q-}{$R-}{$INLINE ON}

uses BoundChangesStartUnit;

type
  TBound = class
    Last: Int64;
  end;

var
  Bound: TBound;
  Scale: array of Int64;

function ChangeCall(var Start: Int64): Int64; noinline;
begin
  Start := 2;
  Result := 3;
end;

function ChangeInline(var Start: Int64): Int64; inline;
begin
  Start := 2;
  Result := 3;
end;

function FieldStart(First: Int64): Int64; noinline;
var
  I: Int64;
begin
  Result := 0;
  for I := First to Bound.Last do
    Result := Result + I * Scale[0];
end;

procedure CheckChanges(Kind: Integer);
var
  First, I, Sum: Int64;
begin
  First := 1;
  Sum := 0;
  case Kind of
    0: for I := First to ChangeCall(First) do
         Sum := Sum + I * Scale[0];
    1: for I := First to ChangeInline(First) do
         Sum := Sum + I * Scale[0];
    2: for I := First to ChangePpu(First) do
         Sum := Sum + I * Scale[0];
  end;
  WriteLn(Sum, '/', First);
end;

begin
  SetLength(Scale, 1);
  Scale[0] := 3;
  Bound := TBound.Create;
  Bound.Last := 3;
  WriteLn('field ', FieldStart(1));
  CheckChanges(0);
  CheckChanges(1);
  CheckChanges(2);
  Bound.Free;
end.
