program pointer_skip;
{$mode delphi}

var G: Cardinal;

procedure Probe(P: PCardinal; Take: Boolean); noinline;
var U: NativeUInt;
begin
  U := NativeUInt(P);
  if Take then U := Cardinal(G);
  PCardinal(U)^ := Cardinal(U);
end;

begin
  if NativeUInt(@G) > High(Cardinal) then
  begin
    Probe(@G, False);
    if G <> Cardinal(NativeUInt(@G)) then Halt(1);
    Writeln('POINTER_SKIP_PASS high');
  end
  else Writeln('POINTER_SKIP_PASS low');
end.
