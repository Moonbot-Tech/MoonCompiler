program ordinal_iteration_semantic;

{$IFDEF FPC}
  {$mode delphi}
  {$modeswitch inlinevars}
{$ELSE}
  {$APPTYPE CONSOLE}
{$ENDIF}
{$R+}{$Q+}{$INLINE OFF}

uses
  {$IFDEF FPC}
  mormot.core.fpcx64mm,
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  {$ENDIF}
  SysUtils;

type
  TCode = (cNone, cOne, cTwo, cThree, cFour, cFive);

var
  Codes: set of TCode;
  Item: TCode;
  Seen, Calls, First: Integer;
  A, B: Integer;

function Width(Value: Byte): Integer; overload;
begin
  Result := 10 + Value;
end;

function Width(Value: Integer): Integer; overload;
begin
  Result := 40 + Value;
end;

procedure CheckTypes(Left, Right: Byte; Flag: Boolean);
var
  Code: Integer;
begin
  Code := 0;
  for var N in [Left, Right] do Code := Code * 100 + Width(N);
  If Code <> 1211 then Halt(10);

  Code := 0;
  for var N in [Byte(1), Byte(2)] do Code := Code * 100 + Width(N);
  If Code <> 4142 then Halt(11);

  Code := 0;
  for var N in [Left, Succ(Left)] do Code := Code * 100 + Width(N);
  If Code <> 4243 then Halt(12);

  Code := 0;
  for var N in [Ord(Flag), Right] do Code := Code * 100 + Width(N);
  If Code <> 4041 then Halt(13);
end;

function Next(Value: Integer): Integer;
begin
  Calls := Calls * 10 + Value;
  If Value = 4 then raise EAbort.Create('input');
  Result := Value;
end;

begin
  { A set variable is unordered and enumerates in ascending order. }
  Codes := [cTwo, cThree, cFive, cOne];
  Seen := 0;
  for var Code in Codes do Seen := 10 * Seen + Ord(Code);
  If Seen <> 1235 then Halt(1);

  Seen := 0;
  for var Code in [cFive, cOne..cThree] do Seen := 10 * Seen + Ord(Code);
  If Seen <> 1235 then Halt(2);

  { The first item gets the first input. All values occur exactly once
    in this list, so counting iterations alone cannot detect a reorder. }
  Seen := 0;
  for var Code in [cTwo, cThree, cFive, cOne] do Seen := 10 * Seen + Ord(Code);
  If Seen <> 2351 then Halt(3);

  Seen := 0;
  for Item in [cFive, cOne, cFive] do Seen := 10 * Seen + Ord(Item);
  If Seen <> 515 then Halt(4);

  Seen := 0;
  for var Code in ([cFive, cOne]) do Seen := 10 * Seen + Ord(Code);
  If Seen <> 15 then Halt(5);

  A := 3;
  B := 2;
  Seen := 0;
  for var N in [A, B, A] do begin
    Seen := Seen * 10 + N;
    A := 9;
    B := 8;
  end;
  If Seen <> 323 then Halt(6);

  Calls := 0;
  First := 0;
  for var N in [Next(3), Next(1), Next(2)] do begin
    First := N;
    break;
  end;
  If (Calls <> 312) or (First <> 3) then Halt(7);

  Calls := 0;
  try
    for var N in [Next(2), Next(4), Next(1)] do Halt(8);
    Halt(8);
  except
    on EAbort do If Calls <> 24 then Halt(8);
  end;

  Seen := 0;
  for var N in [65536, -7, 65536] do Inc(Seen, N);
  If Seen <> 131065 then Halt(9);

  CheckTypes(2, 1, False);
  WriteLn('ORDINAL_ITERATION_PASS');
end.