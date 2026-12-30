program changed_address;
{$mode delphi}

uses SysUtils;

function RegArm(P, Q: PInt64): QWord; noinline;
var B: QWord;
begin
  B := 42;
  If P^ = 7 then P := Q else B := QWord(P^);
  Result := B xor QWord(P);
end;

function ConstArm(P: PInt64): QWord; noinline;
var B: QWord;
begin
  B := 42;
  If P^ = 7 then P := nil else B := QWord(P^);
  Result := B xor QWord(P);
end;

function StableArm(P: PInt64; X: QWord): QWord; noinline;
var A, B: QWord;
begin
  A := 1;
  B := 2;
  If P^ = 7 then A := X else B := QWord(P^);
  Result := A xor B;
end;

var X, Y: Int64;
begin
  X := 7;
  Y := 9;
  try
    If (RegArm(@X, nil) <> 42) or
      (ConstArm(@X) <> 42) or
      (RegArm(@Y, nil) <> (9 xor QWord(@Y))) or
      (ConstArm(@Y) <> (9 xor QWord(@Y))) or
      (StableArm(@X, 11) <> 9) or
      (StableArm(@Y, 11) <> 8) then Halt(1);
    Writeln('CMOV_ADDRESS_PASS');
  except
    on E: EAccessViolation do begin
      Writeln('CMOV_ADDRESS_ACCESS_VIOLATION');
      Halt(1);
    end;
  end;
end.
