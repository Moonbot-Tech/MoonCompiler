program conditional_store;
{$mode delphi}

uses Math, SysUtils, {$ifdef Windows} Windows {$else} BaseUnix {$endif};

type
  TLocalRecord = record
    Value: Int64;
  end;
  TData = record
    I: Int64;
    F, HighPrice: Double;
    LowSingle, HighSingle: Single;
    A: array[0..1] of Int64;
  end;
  PData = ^TData;

procedure UpdateDouble(P: PData; V: Double); noinline;
begin
  P^.F := Math.Min(V, P^.F);
  P^.HighPrice := Math.Max(V, P^.HighPrice);
end;

procedure UpdateSingle(P: PData; V: Single); noinline;
begin
  P^.LowSingle := Math.Min(V, P^.LowSingle);
  P^.HighSingle := Math.Max(V, P^.HighSingle);
end;

function MaybeSetInt(P: PInt64; A: Int64): Int64; noinline;
begin
  If A < P^ then P^ := A;
  Result := P^;
end;

function MaybeSetFloat(P: PDouble; A: Double): Double; noinline;
begin
  If A < P^ then P^ := A;
  Result := P^;
end;

function MaybeSetFloatMax(P: PDouble; A: Double): Double; noinline;
begin
  If A > P^ then P^ := A;
  Result := P^;
end;

{$push}{$optimization nominmaxstore}
procedure StrictMin(P: PDouble; A: Double); inline;
begin
  If A < P^ then P^ := A;
end;
{$pop}

procedure Mixed(P, Q: PDouble; A: Double); noinline;
begin
  StrictMin(P, A);
  {$push}{$optimization minmaxstore}{$O-}
  If A < P^ then P^ := A;
  {$pop}
  {$push}{$optimization nominmaxstore}
  If A < P^ then P^ := A;
  {$pop}{$optimization noeffectobserve}
  If A > Q^ then Q^ := A;
end;

procedure VolatileMin(P: PDouble; A: Double); noinline;
begin
  If A < Volatile(P^) then P^ := A;
end;

function Local(A, B: Int64): Int64; noinline;
var X: Int64;
begin
  X := B;
  If A < X then X := A;
  Result := X;
end;

function ExplicitBoth(P: PInt64; A: Int64): Int64; noinline;
begin
  If A < P^ then P^ := A else P^ := P^;
  Result := P^;
end;

function ArrayArg(var A: array of Int64; I: Integer; V: Int64): Int64; noinline;
begin
  If V < A[I] then A[I] := V;
  Result := A[I];
end;

function LocalArray(I: Integer; V: Int64): Int64; noinline;
var A: array[0..1] of Int64;
begin
  A[0] := 7;
  A[1] := 7;
  If V < A[I] then A[I] := V;
  Result := A[I];
end;

function LocalRecord(A, B: Int64): Int64; noinline;
var R: TLocalRecord;
begin
  R.Value := B;
  If A < R.Value then R.Value := A;
  Result := R.Value;
end;

var
  Memory: Pointer;
  Data: PData;
  Values: array[0..1] of Int64;
  NaNBits: QWord;
  NaNValue: Double;
{$ifdef Windows}
  OldProtect: Cardinal;
{$endif}
begin
  NaNBits := $7ff8000000000001;
  Move(NaNBits, NaNValue, SizeOf(NaNValue));
{$ifdef Windows}
  Memory := VirtualAlloc(nil, 4096, MEM_COMMIT or MEM_RESERVE, PAGE_READWRITE);
  If Memory = nil then Halt(2);
{$else}
  Memory := fpMMap(nil, 4096, PROT_READ or PROT_WRITE, MAP_PRIVATE or MAP_ANONYMOUS, -1, 0);
  If Memory = Pointer(-1) then Halt(2);
{$endif}
  Data := PData(Memory);
  Data^.F := NaNValue;
  Data^.HighPrice := -0.0;
  UpdateDouble(Data, 0.0);
  If (PQWord(@Data^.F)^ <> NaNBits) or (PQWord(@Data^.HighPrice)^ <> QWord($8000000000000000)) then Halt(10);
  Data^.LowSingle := -0.0;
  Data^.HighSingle := 1;
  UpdateSingle(Data, 0);
  If (PCardinal(@Data^.LowSingle)^ <> $80000000) or (Data^.HighSingle <> 1) then Halt(11);
  UpdateSingle(Data, 2);
  If Data^.HighSingle <> 2 then Halt(12);
  Data^.I := 7;
  Data^.F := 7.0;
  Data^.A[0] := 7;
  Data^.A[1] := 7;
{$ifdef Windows}
  If not VirtualProtect(Memory, 4096, PAGE_READONLY, OldProtect) then Halt(3);
{$else}
  If fpMProtect(Memory, 4096, PROT_READ) <> 0 then Halt(3);
{$endif}
  try
    Mixed(@Data^.F, @NaNValue, 9.0);
    VolatileMin(@Data^.F, 9.0);
{$ifndef EXPECT_MINMAXSTORE}
    If (MaybeSetInt(@Data^.I, 9) <> 7) or
      (MaybeSetFloat(@Data^.F, 9.0) <> 7.0) or
      (MaybeSetFloatMax(@Data^.F, 5.0) <> 7.0) or
      (MaybeSetFloatMax(@Data^.F, NaNValue) <> 7.0) or
      (ArrayArg(Data^.A, 0, 9) <> 7) then Halt(4);
{$endif}
  except
    on E: EAccessViolation do begin
      Writeln('COND_MINMAX_ACCESS_VIOLATION');
      Halt(5);
    end;
  end;
{$ifdef Windows}
  If not VirtualProtect(Memory, 4096, PAGE_READWRITE, OldProtect) then Halt(6);
{$else}
  If fpMProtect(Memory, 4096, PROT_READ or PROT_WRITE) <> 0 then Halt(6);
{$endif}
  If (MaybeSetInt(@Data^.I, 5) <> 5) or
    (MaybeSetFloat(@Data^.F, 5.0) <> 5.0) or
    (MaybeSetFloatMax(@Data^.F, 9.0) <> 9.0) or
    (Local(9, 7) <> 7) or (Local(5, 7) <> 5) or
    (LocalRecord(9, 7) <> 7) or (LocalRecord(5, 7) <> 5) or
    (LocalArray(0, 9) <> 7) or (LocalArray(1, 5) <> 5) then Halt(7);
  Data^.I := 7;
  If (ExplicitBoth(@Data^.I, 9) <> 7) or
    (ExplicitBoth(@Data^.I, 5) <> 5) then Halt(8);
  Values[0] := 7;
  Values[1] := 7;
  If (ArrayArg(Values, 0, 9) <> 7) or
    (ArrayArg(Values, 1, 5) <> 5) then Halt(9);
{$ifdef Windows}
  VirtualFree(Memory, 0, MEM_RELEASE);
{$else}
  fpMUnMap(Memory, 4096);
{$endif}
  Writeln('COND_MINMAX_PASS');
end.
