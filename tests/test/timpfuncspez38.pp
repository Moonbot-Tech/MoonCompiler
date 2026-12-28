program timpfuncspez38;

{$mode Delphi}

uses
  uimpfuncspez38b,
  uimpfuncspez38a;

var
  S: RawByteString;
  A: TArray<Integer>;
begin
  if Test(S)<>1 then
    Halt(1);
  if Test(A)<>2 then
    Halt(2);
end.
