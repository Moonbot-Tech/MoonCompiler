program ArmPair;
{$mode delphi}
type
  THeader = packed record
    Kind, Count: Integer;

    procedure Init(K: Integer); inline;
    procedure Load(K, N: Integer);
  end;
procedure THeader.Init(K: Integer);
begin
  Kind := K;
  Count := 0;

end;
procedure THeader.Load(K, N: Integer);
begin
  Init(K);
  Count := N;
end;
var
  H: THeader;
{$inline off}
begin
  H.Load(7, 5);
  Writeln(H.Kind, ' ', H.Count);
  If (H.Kind <> 7) or (H.Count <> 5) then Halt(1);
end.
