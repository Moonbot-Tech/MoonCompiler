program OverlayClient;
{$mode delphi}{$Q-}{$R-}
uses OverlayUnit;
function ReadBack(N: Integer): Cardinal; noinline;
var R: TOverlay;
begin
  R.Whole:=$00010002;
  Result:=0;
  while N>0 do begin
    R.Lo:=R.Lo+1;
    Result:=Result+R.Whole;
    Dec(N);
  end;
end;
function ReadBackCopy(N: Integer): Cardinal; noinline;
var R: TOverlayCopy;
begin
  R.Whole:=$00010002;
  Result:=0;
  while N>0 do begin
    R.Lo:=R.Lo+1;
    Result:=Result+R.Whole;
    Dec(N);
  end;
end;
begin
  Writeln(ReadBack(0));
  Writeln(ReadBack(1));
  Writeln(ReadBack(2));
  Writeln(ReadBackCopy(1));
end.
