program tw16770;

{$IFDEF FPC}{$mode delphi}{$ENDIF}
{$R+}

uses SysUtils;

procedure Test(Count: Word; Expected: Integer);
var
  I, Visits: Integer;
  W: Word;
begin
  { In Delphi mode Pred(Word) returns Integer. An empty range is valid. }
  Visits := 0;
  for I := 0 to Pred(Count) do
    Inc(Visits);
  If Visits <> Count then Halt(1);
  If SizeOf(Pred(Count)) <> SizeOf(Integer) then Halt(2);
  If Pred(Count) <> Expected then Halt(3);

  { The range check belongs to the narrowing assignment. }
  try
    W := Pred(Count);
  except
    on ERangeError do
      If Count = 0 then Exit else raise;
  end;
  If (Count = 0) or (W <> Expected) then Halt(4);
end;

begin
  Test(0, -1);
  Test(High(Word), 65534);
end.
