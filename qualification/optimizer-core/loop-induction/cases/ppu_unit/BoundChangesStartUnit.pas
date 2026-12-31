unit BoundChangesStartUnit;
{$mode delphi}

interface

function ChangePpu(var Start: Int64): Int64; inline;

implementation

function ChangePpu(var Start: Int64): Int64;
begin
  Start := 2;
  Result := 3;
end;

end.
