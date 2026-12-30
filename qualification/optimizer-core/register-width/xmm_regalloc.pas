program xmm_regalloc;
{$mode delphi}

var
  G: Double;

function Probe(Id: QWord; Wide: Boolean): QWord; noinline;
begin
  Result := Id;
  G := G * 2.0;
  If not Wide then
    Result := Cardinal(Result);
end;

begin
  G := 3.0;
  Writeln(Probe($100000007, True));
  Writeln(Probe($100000007, False));
  Writeln(G:0:0);
end.
