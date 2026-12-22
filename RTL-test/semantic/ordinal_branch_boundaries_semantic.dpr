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
  Calls, CurrentLimit, UCalls, ICalls: Integer;

function ReadLimit(I: Integer): Integer; overload;
begin
  Inc(Calls);
  Result := I;
end;

function ReadLimit: Integer; overload;
begin
  Result := ReadLimit(CurrentLimit);
end;

function ReadU(U: UInt64): UInt64;
begin
  Inc(UCalls);
  Result := U;
end;

function ReadI(I: Integer): Integer;
begin
  Inc(ICalls);
  Result := I;
end;

{$Q+}{$R+}
procedure CheckCall(U: UInt64; I, Limit: Integer; Expected: Boolean);
var
  Less: Boolean;
begin
  Calls := 0;
  Less := UInt64(U + I) < ReadLimit(Limit);
  If (Less <> Expected) or (Calls <> 1) then Halt(1);

  { A direct branch can bypass materializing the Boolean. }
  Calls := 0;
  CurrentLimit := Limit;
  If UInt64(U + I) < ReadLimit() then begin
    If not Expected then Halt(5);
  end else If Expected then Halt(6);
  If Calls <> 1 then Halt(7);

  { Calls on both sides can change which operand the backend evaluates first. }
  UCalls := 0;
  ICalls := 0;
  Calls := 0;
  Less := UInt64(ReadU(U) + ReadI(I)) < ReadLimit(Limit);
  If (Less <> Expected) or (UCalls <> 1) or (ICalls <> 1) or (Calls <> 1) then Halt(8);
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
  CheckCall(5, -1, -1, False);
  CheckCall(5, 1, 5, False);
  CheckCall(5, 1, 6, False);
  CheckCall(5, 1, 7, True);
  CheckBranch(High(Word), False, High(UInt64), -1);
  CheckBranch(High(Word), True, High(UInt64), -1);
  WriteLn('ORDINAL_BRANCH_BOUNDARIES_PASS');
end.
