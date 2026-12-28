program GuardMatrix;
{$mode delphiunicode}
uses SysUtils, GuardUnit;
{$I GuardTypes.inc}

procedure Run; noinline;
begin
  {$I GuardLoop.inc}
end;

begin
  Active:=True;
  Run;
  Verify;
  {$I GuardLoop.inc}
  Verify;
  Active:=False;
  WriteLn('GUARD_MAIN_PASS');
end.
