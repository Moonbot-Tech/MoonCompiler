unit GuardUnit;
{$mode delphiunicode}
interface
implementation
uses SysUtils;
{$I GuardTypes.inc}

initialization
  Active:=True;
  {$I GuardLoop.inc}
  Verify;
  Active:=False;
finalization
  Active:=True;
  {$I GuardLoop.inc}
  Verify;
  Active:=False;
  WriteLn('GUARD_UNIT_PASS');
end.
