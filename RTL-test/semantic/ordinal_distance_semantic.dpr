program ordinal_distance_semantic;

{$IFDEF FPC}
  {$mode delphi}
{$ELSE}
  {$APPTYPE CONSOLE}
{$ENDIF}
{$R-}{$Q-}{$INLINE OFF}

uses
  {$IFDEF FPC}
  mormot.core.fpcx64mm,
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  {$ENDIF}
  SysUtils;

type
  TTick = type UInt64;

procedure CheckNative(U: NativeUInt);
begin
  If System.Abs(U) <> 1 then Halt(8);
  {$IFDEF MOONCOMPILER_FULLVERSION}
  If System.Abs(Int128(U)) <> Int128(High(NativeUInt)) then Halt(9);
  {$ENDIF}
end;

procedure CheckWidths(A, B: Cardinal; C, D: TTick);
begin
  If (SizeOf(Abs(A - B)) <> 4) or (Abs(A - B) <> 1) then Halt(3);
  If (SizeOf(Abs(C - D)) <> 8) or (Abs(C - D) <> 1) then Halt(4);
end;

procedure Check(Current, Previous: UInt64; Expected: Int64);
var
  Value: Int64;
  Refresh: Boolean;
begin
  { These counters fit in Int64. Cast before subtraction to specify
    signed distance even when the second sample arrives late. }
  If Abs(Int64(Current) - Int64(Previous)) <> Expected then Halt(1);
  Value := Int64(Abs(Current - Previous));
  Refresh := Abs(Current - Previous) > 1000;
  If (Value <> Expected) or (Refresh <> (Expected > 1000)) then Halt(2);
end;

{$Q+}
procedure CheckedDifference(Current, Previous: UInt64);
var
  V: Int64;
begin
  { The subtraction itself must still trap before Abs runs. }
  try
    V := Int64(Abs(Current - Previous));
    raise Exception.Create('missing overflow ' + IntToStr(V));
  except
    on EIntOverflow do ;
  end;
end;

procedure CheckedSum(U, V: UInt64);
var
  S, X: Int64;
begin
  { A corrected Abs alone made both additions silently return zero.
    The actual sum after applying the Delphi Abs rule is 2^64. }
  try
    X := Int64(V + Abs(U));
    raise Exception.Create('unchecked direct sum ' + IntToStr(X));
  except
    on EIntOverflow do ;
  end;
  S := Int64(Abs(U));
  try
    X := Int64(V + S);
    raise Exception.Create('unchecked stored sum ' + IntToStr(X));
  except
    on EIntOverflow do ;
  end;
end;

begin
  CheckNative(High(NativeUInt));
  CheckWidths(9999, 10000, 9999, 10000);
  Check(10000, 10000, 0);
  Check(10001, 10000, 1);
  Check(9999, 10000, 1);
  Check(11000, 10000, 1000);
  Check(9000, 10000, 1000);
  Check(11001, 10000, 1001);
  Check(8999, 10000, 1001);
  CheckedDifference(9999, 10000);
  CheckedSum(UInt64($8000000000000001), UInt64($8000000000000001));
  WriteLn('ORDINAL_DISTANCE_PASS');
end.
