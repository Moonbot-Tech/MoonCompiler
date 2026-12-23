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

procedure CheckAnnihilator(U: UInt64; I, Mask: Integer);
var
  X: Int64;
begin
  UCalls := 0;
  try
    X := (ReadU(U) - I) and Mask;
    raise Exception.Create(IntToStr(X));
  except
    on EIntOverflow do If UCalls <> 1 then Halt(19);
  end;
  UCalls := 0;
  {$IFDEF MOONCOMPILER_FULLVERSION}
  try
    X := (ReadU(U) - I) and 0;
    raise Exception.Create(IntToStr(X));
  except
    on EIntOverflow do If UCalls <> 1 then Halt(20);
  end;
  {$ELSE}
  { DCC64 drops the checked subtraction only with a constant mask. }
  X := (ReadU(U) - I) and 0;
  If (X <> 0) or (UCalls <> 1) then Halt(20);
  {$ENDIF}
end;

function BoundAfter(U: UInt64; I, D: Integer): Integer;
begin
  Result := Ord(UInt64(U + I) < Succ(D));
end;

function BoundBefore(U: UInt64; I, D: Integer): Integer;
begin
  Result := Ord(Succ(D) > UInt64(U + I));
end;

procedure CheckBound(U: UInt64; I, D, Index: Integer; const S: string; B: Boolean);
var
  N: Integer;
begin
  N := 0;
  If UInt64(U + Succ(AtomicIncrement(N))) < D then Halt(29);
  If N <> 1 then Halt(30);
  If SizeOf(Pred(Ord(B))) <> SizeOf(Integer) then Halt(31);
  If SizeOf(Succ(Ord(B))) <> SizeOf(Integer) then Halt(32);
  try
    If UInt64(U + Succ(Ord(S[Index]))) < D then Halt(33);
    Halt(34);
  except
    on ERangeError do ;
  end;
  If BoundAfter(U, I, D) <> 0 then Halt(21);
  If BoundBefore(U, I, D) <> 0 then Halt(22);
  {$IFDEF MOONCOMPILER_FULLVERSION}
  { Direct branches must agree with the two materialized comparisons. }
  If UInt64(U + I) < Succ(D) then Halt(27);
  If Succ(D) > UInt64(U + I) then Halt(28);
  {$ENDIF}
  If Pred(Ord(B)) <> -1 then Halt(23);
  If Succ(Ord(B)) <> 1 then Halt(24);
  try
    If Ord(UInt64(U + Ord(S[Index])) < D) <> 0 then Halt(25);
    Halt(26);
  except
    on ERangeError do ;
  end;
end;

procedure CheckReflected(U: UInt64; I: Integer; D: Int64);
begin
  { With an implicit Int64 result we evaluate the checked addition in
    both directions. An explicit UInt64 cast is covered by CheckCall. }
  try
    If U + I > D then Halt(15);
    Halt(16);
  except
    on EIntOverflow do ;
  end;
  {$IFDEF MOONCOMPILER_FULLVERSION}
  try
    If D < U + I then Halt(17);
    Halt(18);
  except
    on EIntOverflow do ;
  end;
  {$ELSE}
  { DCC64 skips the overflow only when the negative bound comes first. }
  If not (D < U + I) then Halt(17);
  {$ENDIF}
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
  V := ((U div Int64(1)) xor 31) div 2;
  If V <> 9223372036854775792 then Halt(13);
  If D > (((U div Int64(1)) xor 31) div 2) then Halt(14);
  {$IFDEF MOONCOMPILER_FULLVERSION}
  If ((((U div Int64(1)) xor 31) div 2) < D) <> (V < D) then Halt(4);
  {$ELSE}
  { DCC64 contradicts the reverse and stored comparisons on this branch. }
  If not ((((U div Int64(1)) xor 31) div 2) < D) then Halt(4);
  {$ENDIF}
end;

{$Q+}{$R-}
procedure CheckDebit(Available: UInt64; Count: Word; RoundDown: Boolean);
var
  Remaining: UInt64;
begin
  { A small counter can underflow even when the mask fits in one byte. }
  try
    Remaining := Available - (Count and not Ord(RoundDown));
    If Remaining <> 0 then Halt(9);
  except
    on EIntOverflow do begin
      If Available <> 1 then raise;
      exit;
    end;
  end;
  If Available <> 2 then Halt(10);
end;

{$Q-}{$R+}
procedure CheckWideMask(Flags: Word; ClearLowBit: Boolean; Base: UInt64);
begin
  If Int64((Flags and not Ord(ClearLowBit)) + Base) <> 253 then Halt(11);
end;

{$Q-}{$R-}
procedure CheckOrdering(U: UInt64; Delta: Integer);
var
  Less, Equal, Greater: Boolean;
begin
  { Correcting just one comparison must not leave the three unordered. }
  Less := U + Delta < 0;
  Equal := U + Delta = 0;
  Greater := U + Delta > 0;
  If Ord(Less) + Ord(Equal) + Ord(Greater) <> 1 then Halt(12);
end;

begin
  CheckDebit(1, 3, True);
  CheckDebit(2, 3, True);
  CheckWideMask(255, True, High(UInt64));
  CheckOrdering(0, -1);
  CheckOrdering(High(UInt64), 0);
  CheckOrdering(0, 0);
  CheckAnnihilator(1, 3, 0);
  CheckBound(5, -1, -2, 2, 'X', False);
  CheckReflected(5, -1, -1);
  CheckCall(5, -1, -1, False);
  CheckCall(5, 1, 5, False);
  CheckCall(5, 1, 6, False);
  CheckCall(5, 1, 7, True);
  CheckBranch(High(Word), False, High(UInt64), -1);
  CheckBranch(High(Word), True, High(UInt64), -1);
  WriteLn('ORDINAL_BRANCH_BOUNDARIES_PASS');
end.
