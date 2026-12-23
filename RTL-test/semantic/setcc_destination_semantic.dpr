program setcc_destination_semantic;

{$IFDEF FPC}
  {$mode delphi}
{$ELSE}
  {$APPTYPE CONSOLE}
{$ENDIF}
{$INLINE OFF}
{$R-}{$Q-}

uses
  {$IFDEF FPC}
  mormot.core.fpcx64mm,
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  {$ENDIF}
  SysUtils;

type
  TFlags = packed record
    Before: Byte;
    BelowZero, AtLeastZero: Boolean;
    After: Byte;
  end;

const
  Initial: TFlags = (Before: 55; BelowZero: True; AtLeastZero: False; After: 77);

var
  Calls: Integer;
  Saved: TFlags;

function ReadCount(Value: UInt64): UInt64;
begin
  Inc(Calls);
  Result := Value;
end;

procedure Store(Value: UInt64; Offset: Integer; var Flags: TFlags);
begin
  Flags.BelowZero := UInt64(ReadCount(Value) + Offset) < 0;
  Flags.AtLeastZero := UInt64(ReadCount(Value) + Offset) >= 0;
end;

procedure Check(const Flags: TFlags);
begin
  If Flags.BelowZero or not Flags.AtLeastZero then Halt(1);
  If (Flags.Before <> Initial.Before) or (Flags.After <> Initial.After) then Halt(2);
end;

procedure Run(Value: UInt64; Offset: Integer);
var
  Local: TFlags;
  Items: array[0..3] of TFlags;
  K: Integer;
begin
  { Both constant outcomes still need their byte store and the input call.
    Cover a var parameter, a global symbol and an indexed address. }
  Calls := 0;
  Local := Initial;
  Saved := Initial;
  K := Offset and 3;
  Items[K] := Initial;
  Store(Value, Offset, Local);
  Saved.BelowZero := ReadCount(Value) < 0;
  Saved.AtLeastZero := ReadCount(Value) >= 0;
  Items[K].BelowZero := UInt64(ReadCount(Value) + Offset) < 0;
  Items[K].AtLeastZero := UInt64(ReadCount(Value) + Offset) >= 0;
  Check(Local);
  Check(Saved);
  Check(Items[K]);
  If Calls <> 6 then Halt(3);

  { A nonconstant comparison must still inspect the value. }
  Local.BelowZero := ReadCount(Value) < 1;
  Local.AtLeastZero := ReadCount(Value) >= 1;
  If Local.BelowZero <> (Value = 0) then Halt(4);
  If Local.AtLeastZero <> (Value <> 0) then Halt(5);
  If Calls <> 8 then Halt(6);
end;

begin
  Run(0, 0);
  Run(1, -1);
  Run(High(UInt64), 2);
  WriteLn('SETCC_DESTINATION_PASS');
end.
