{ %OPT=-O2 }
program tmaskedresultflags;

{$mode delphi}

type
  TCounter = class
    Value, Groups: Integer;
    procedure Advance;
  end;

procedure TCounter.Advance;
begin
  Inc(Value);
  if (Value and $ff) = 0 then
    Inc(Groups);
end;

function SubWordNonzero(var Value: Int64): Boolean;
begin
  Dec(Value);
  Result := (Value and $ffff) <> 0;
end;

function ShiftByteZero(var Value: Cardinal): Boolean;
begin
  Value := Value shl 3;
  Result := (Value and $ff) = 0;
end;

function XorByteZero(var Value: QWord; Mask: QWord): Boolean;
begin
  Value := Value xor Mask;
  Result := (Value and $ff) = 0;
end;

function FullWidthZero(Value, Delta: Integer): Boolean;
begin
  Inc(Value, Delta);
  Result := Value = 0;
end;

var
  C: TCounter;
  I: Integer;
  Wide: Int64;
  Shifted: Cardinal;
  Bits: QWord;
begin
  C := TCounter.Create;
  for I := 1 to 512 do
    begin
      C.Advance;
      if (C.Value <> I) or (C.Groups <> I div 256) then
        Halt(1);
    end;
  C.Free;

  Wide := $10001;
  if SubWordNonzero(Wide) then Halt(2);
  if not SubWordNonzero(Wide) then Halt(3);
  Wide := -65535;
  if SubWordNonzero(Wide) then Halt(4);

  Shifted := $20;
  if not ShiftByteZero(Shifted) then Halt(5);
  Shifted := $21;
  if ShiftByteZero(Shifted) then Halt(6);

  Bits := QWord($100000001);
  if not XorByteZero(Bits, 1) then Halt(7);
  if XorByteZero(Bits, 1) then Halt(8);

  if FullWidthZero(255, 1) then Halt(9);
  if not FullWidthZero(-1, 1) then Halt(10);
end.
