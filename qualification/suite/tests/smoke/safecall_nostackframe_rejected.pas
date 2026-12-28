program safecall_nostackframe_rejected;
{$IFDEF FPC}
  {$mode delphi}
  {$if not (defined(DARWIN) and defined(CPUAARCH64) and not defined(IOS) and not defined(IPHONESIM))}
    {$asmmode intel}
  {$endif}
{$ENDIF}

{ A safecall wrapper needs a frame for its HRESULT.  An explicit
  nostackframe directive cannot describe that routine. }
procedure Conflicting; safecall; assembler; nostackframe;
asm
  nop
end;

begin
  Conflicting;
end.
