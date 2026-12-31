program BoundConsumer;
{$ifdef FPC}{$mode delphi}{$endif}{$Q-}{$R-}
{$APPTYPE CONSOLE}
{$INLINE OFF}
function OldEnd(I: Int64): Int64; {$ifdef FPC}noinline;{$endif}
begin
  Result := 0;
  for I := 1 to I*3 do Result := Result + I;
end;
function OldBegin(I: Int64): Int64; {$ifdef FPC}noinline;{$endif}
begin
  Result := 0;
  for I := I*3 to 6 do Result := Result + I;
end;
begin
  Writeln('upper ', OldEnd(2));
  Writeln('lower ', OldBegin(1));
end.
