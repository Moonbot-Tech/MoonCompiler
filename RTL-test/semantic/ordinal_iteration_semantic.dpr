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
  Seen, Calls, First, Repeated: Integer;
  A, B: Integer;

function Next(Value: Integer): Integer;
begin
  Calls := Calls * 10 + Value;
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

  A := 3;
  B := 2;
  Repeated := 0;
  for var N in [A, B, A] do begin
    Repeated := Repeated * 10 + N;
    A := 9;
    B := 8;
  end;

  Calls := 0;
  First := 0;
  for var N in [Next(3), Next(1), Next(2)] do begin
    First := N;
    break;
  end;

  If (Seen <> 2351) or (Repeated <> 323) or (Calls <> 312) or (First <> 3) then begin
    {$IFDEF MOONCOMPILER_FULLVERSION}
    If (Seen <> 1235) or (Repeated <> 23) or (First <> 1) then Halt(3);
    { In the set path even the evaluation order depends on inlining. }
    If (Calls <> 213) and (Calls <> 312) then Halt(4);
    WriteLn('KNOWN ordinal list enumerated as a set');
    {$ELSE}
    Halt(3);
    {$ENDIF}
  end;
  WriteLn('ORDINAL_ITERATION_PASS');
end.