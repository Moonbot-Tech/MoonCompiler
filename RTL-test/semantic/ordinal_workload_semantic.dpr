program ordinal_workload_semantic;

{$IFDEF FPC}
  {$mode delphi}
{$ELSE}
  {$APPTYPE CONSOLE}
{$ENDIF}
{$Q-}{$R-}

uses
  {$IFDEF FPC}
  mormot.core.fpcx64mm,
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  {$ENDIF}
  SysUtils;

procedure Check(OK: Boolean; const Name: string);
begin
  If not OK then raise Exception.Create(Name);
end;

{ The full unsigned identifier can exceed High(Int64). Only its bucket
  enters the multiplication. Check the actual branch at the deadline. }
procedure Schedule(ID: UInt64; Active, Initial, Expected, Flat: Integer; Tick: Int64; Prev: UInt64);
var
  Delay: Integer;
begin
  Delay := Initial + (10 + ID mod 100) * (Active * 2 + 10);
  Check(Delay = Expected, 'scaled delay');
  Check(Abs(Tick - Prev) < Delay, 'one tick inside');
  Check(Abs(Tick - Prev - 1) = Delay, 'rollback boundary');
  Check(Abs(Tick + 2 * Expected - 1 - Prev) = Delay, 'forward boundary');
  Delay := Initial + (ID mod 100) * 10;
  Check(Delay = Flat, 'flat delay');
end;

procedure Window(Clock: UInt64; Started, Deadline: Int64; Count: Integer; Expected: Boolean);
begin
  Check(((Clock >= Deadline) and (Clock - Started >= Count)) = Expected, 'deadline');
  Check(((Deadline <= Clock) and (Count <= Clock - Started)) = Expected, 'reversed deadline');
end;

procedure Bitmap(Last: Int64; Bits: UInt64; Index: Integer);
var
  Tail: Byte;
  I: Integer;
begin
  Tail := $FF;
  If Last mod 8 <> 0 then Tail := Tail and Byte((1 shl (Last mod 8)) - 1);
  for I := 0 to 7 do
    Check((((Tail shr I) and 1) <> 0) = (I <= ((Last - 1) and 7)), 'tail');
  Check(((Bits shr Index) and 1) <> 0, 'selected bit');
  Check((Bits and not (UInt64(1) shl Index)) = 0, 'clear only selected bit');
end;

procedure ScaleBound(Value: Int64; Scale: Integer; Fits: Boolean);
begin
  Check(((Value >= Low(Int64) div Scale) and (Value <= High(Int64) div Scale)) = Fits, 'scale bounds');
end;

procedure Align(Last, First, Period, Expected: Int64);
begin
  Check(Last - (Last - First) div Period * Period = Expected, 'time alignment');
end;

var
  I: Integer;
  Bit: UInt64;
begin
  Schedule(0, 0, 5000, 5100, 5000, 94901, 100000);
  Schedule(99, 92, 2000, 23146, 2990, 76855, 100000);
  Schedule(High(UInt64), 1, 3000, 3300, 3150, 96701, 100000);
  Window(10000, 9700, 10000, 300, True);
  Window(9999, 9700, 10000, 300, False);
  Window(10000, 9701, 10000, 300, False);
  Window(0, 0, -1, 0, True);
  Bit := 1;
  for I := 0 to 63 do begin
    Bitmap(I + 1, Bit, I);
    Bitmap(Int64(4294967297) + I, Bit, I);
    If I < 63 then Bit := Bit + Bit;
  end;
  ScaleBound(Low(Int64), 1, True);
  ScaleBound(High(Int64), 1, True);
  ScaleBound(-9223372036854775, 1000, True);
  ScaleBound(-9223372036854776, 1000, False);
  ScaleBound(9223372036854, 1000000, True);
  ScaleBound(9223372036855, 1000000, False);
  Align(1700000000000000, 1699999399999999, 300000000, 1699999400000000);
  Align(1700000000000000, 1699999999300001, 700000, 1700000000000000);
  WriteLn('ORDINAL_WORKLOAD_PASS');
end.
