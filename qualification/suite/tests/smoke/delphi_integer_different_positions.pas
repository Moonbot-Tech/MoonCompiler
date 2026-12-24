program delphi_integer_different_positions;

{$mode delphi}
{$R+}

procedure Select(A: Int64; B: UInt64; C: Integer); overload;
begin
end;

procedure Select(A: UInt64; B: Int64; C: Integer); overload;
begin
end;

procedure Check(S: Int64);
begin
  { Both signatures narrow C. They match different other positions.
    Preferring the second here would silently skip the range check on B. }
  Select(Int64(1), S, S);
end;

begin
  Check(-1);
end.
