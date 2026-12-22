program signed_displacement_semantic;

{$IFDEF FPC}
  {$mode delphi}
{$ELSE}
  {$APPTYPE CONSOLE}
{$ENDIF}
{$INLINE OFF}{$Q-}{$R-}

uses
  {$IFDEF FPC}
  mormot.core.fpcx64mm,
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  {$ENDIF}
  SysUtils;

function Half(U: UInt64): Int64;
begin
  Result := Int64((U - Low(Integer)) div 2);
end;

procedure Check(I: Int64);
begin
  If (I - Low(Integer)) div 2 <> (I + Int64(2147483648)) div 2 then Halt(2);
  If (I - (-2147483647)) div 2 <> (I + 2147483647) div 2 then Halt(3);
  If (I - High(Integer)) div 2 <> (I + (-2147483647)) div 2 then Halt(4);
end;

{$Q+}
procedure CheckOverflow(I: Int64);
begin
  try
    If I - Low(Integer) > 0 then Halt(5);
    Halt(6);
  except
    on EIntOverflow do exit;
  end;
end;

begin
  If Half(3) <> 1073741825 then Halt(1);
  Check(-4294967295);
  Check(0);
  Check(4294967295);
  CheckOverflow(High(Int64));
  WriteLn('SIGNED_DISPLACEMENT_PASS');
end.
