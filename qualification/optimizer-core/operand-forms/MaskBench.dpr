program MaskBench;

{$mode delphi}{$inline off}{$B-}{$Q-}{$R-}

uses
  SysUtils, Classes, System.Diagnostics;

var
  G: Boolean;
  Hits, Count, Index, RoundIndex, K: Integer;
  Pattern: array[0..1023] of Boolean;
  Seed: Cardinal;
  Start, Elapsed: Int64;

function Check(IsSpot: Boolean): Boolean; noinline;
begin
  if IsSpot and G then Exit(True);
  Inc(Hits);
  Result := False;
end;

begin
  K := StrToInt(ParamStr(1));
  Seed := 77;
  G := K <> 0;
  for Index := 0 to High(Pattern) do
  begin
    Seed := Seed * 1664525 + 1013904223;
    case K of
      0, 1: Pattern[Index] := False;
      2: Pattern[Index] := True;
      3: Pattern[Index] := (Seed shr 31) <> 0;
      4: Pattern[Index] := (Seed shr 26) = 0;
    end;
  end;

  Start := TStopwatch.GetTimeStamp;
  for RoundIndex := 1 to 65536 do
    for Index := 0 to High(Pattern) do
      Inc(Count, Ord(Check(Pattern[Index])));
  Elapsed := TStopwatch.GetTimeStamp - Start;

  if Count + Hits <> 65536 * 1024 then Halt(2);
  WriteLn(Count, ' ', Hits, ' ', Elapsed, ' ', TStopwatch.Frequency);
end.
