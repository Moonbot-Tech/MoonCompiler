program ordinal_branch_boundaries_semantic;

{$IFDEF FPC}
  {$mode delphi}
{$ELSE}
  {$APPTYPE CONSOLE}
{$ENDIF}
{$INLINE OFF}

uses
  {$IFDEF FPC}
  mormot.core.fpcx64mm,
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  {$ENDIF}
  SysUtils;

var
  Calls: Integer;

function ReadLimit(I: Integer): Integer;
begin
  Inc(Calls);
  Result := I;
end;

{$Q+}{$R+}
procedure CheckCall(U: UInt64; I, Limit: Integer);
var
  Less: Boolean;
begin
  Calls := 0;
  Less := UInt64(U + I) < ReadLimit(Limit);
  If Less or (Calls <> 1) then Halt(1);
end;

{$Q-}{$R-}
procedure CheckBranch(W: Word; B: Boolean; U: UInt64; D: Int64);
var
  V: Int64;
begin
  { A wrong number and a wrong branch are separate failures. }
  If (not (W and not Ord(B))) = 0 then Halt(2);
  V := not (W and not Ord(B));
  If V = 0 then Halt(3);
  If not ((((U div Int64(1)) xor 31) div 2) < D) then Halt(4);
end;

begin
  CheckCall(5, -1, -1);
  CheckCall(5, 1, 5);
  CheckBranch(High(Word), False, High(UInt64), -1);
  CheckBranch(High(Word), True, High(UInt64), -1);
  WriteLn('ORDINAL_BRANCH_BOUNDARIES_PASS');
end.
