program select_width;
{$mode delphi}{$Q-}{$R-}

function SelectMs(Value: QWord; Wide: Boolean): QWord; ms_abi_default; noinline;
begin
  if not Wide then Value := Cardinal(Value);
  Result := Value;
end;

function SelectSys(Value: QWord; Wide: Boolean): QWord; sysv_abi_default; noinline;
begin
  if not Wide then Value := Cardinal(Value);
  Result := Value;
end;

function NoCopy(Value: QWord; Wide: Boolean): QWord; noinline;
begin
  Inc(Value);
  if not Wide then Value := Cardinal(Value);
  Result := Value;
end;

function Hash32Ms(Value: QWord; Wide: Boolean; Salt: Cardinal): Cardinal; ms_abi_default; noinline;
begin
  if not Wide then Value := Cardinal(Value);
  Result := Cardinal(Value) * Salt + 1;
end;

function Hash32Sys(Value: QWord; Wide: Boolean; Salt: Cardinal): Cardinal; sysv_abi_default; noinline;
begin
  if not Wide then Value := Cardinal(Value);
  Result := Cardinal(Value) * Salt + 1;
end;

function SignLowMs(Value: QWord; Wide: Boolean): Int64; ms_abi_default; noinline;
begin
  if not Wide then Value := Cardinal(Value);
  Result := LongInt(Value);
end;

function SignLowSys(Value: QWord; Wide: Boolean): Int64; sysv_abi_default; noinline;
begin
  if not Wide then Value := Cardinal(Value);
  Result := LongInt(Value);
end;

procedure Check(Value: QWord; Wide: Boolean; Selected, AfterIncrement: QWord);
begin
  if (SelectMs(Value, Wide) <> Selected) or
     (SelectSys(Value, Wide) <> Selected) then Halt(1);
  if NoCopy(Value, Wide) <> AfterIncrement then Halt(2);
  if (Hash32Ms(Value, Wide, 3) <> Cardinal(Value) * 3 + 1) or
     (Hash32Sys(Value, Wide, 3) <> Cardinal(Value) * 3 + 1) then Halt(3);
  if (SignLowMs(Value, Wide) <> LongInt(Value)) or
     (SignLowSys(Value, Wide) <> LongInt(Value)) then Halt(4);
end;

begin
  Check(7, False, 7, 8);
  Check(7, True, 7, 8);
  Check($100000007, False, 7, 8);
  Check($100000007, True, $100000007, $100000008);
  Check(High(QWord), False, $FFFFFFFF, 0);
  Check(High(QWord), True, High(QWord), 0);
  if (SignLowMs($180000000, False) <> -2147483648) or
     (SignLowMs($180000000, True) <> -2147483648) or
     (SignLowSys($180000000, False) <> -2147483648) or
     (SignLowSys($180000000, True) <> -2147483648) then Halt(5);
  Writeln('SELECT_WIDTH_PASS');
end.
