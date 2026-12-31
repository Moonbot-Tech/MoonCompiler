program LoopLimit;
{$ifdef FPC}{$mode delphi}{$endif}{$APPTYPE CONSOLE}{$INLINE OFF}{$Q-}{$R-}
var Scale, Calls, N: Int64;
function Stop3: Int64; {$ifdef FPC}noinline;{$endif}
begin
  Inc(Calls);
  Scale := 5;
  Result := 3;
end;
function Start1: Int64; {$ifdef FPC}noinline;{$endif}
begin
  Inc(Calls);
  Scale := 5;
  Result := 1;
end;
function Run: Int64; {$ifdef FPC}noinline;{$endif}
var I: Int64;
begin
  Result := 0;
  for I := 1 to Stop3 do
    Result := Result + I*Scale;
end;
function Down: Int64; {$ifdef FPC}noinline;{$endif}
var I: Int64;
begin
  Result := 0;
  for I := 3 downto Start1 do
    Result := Result + I*Scale;
end;
function SideStart: Int64; {$ifdef FPC}noinline;{$endif}
var I: Int64;
begin
  Result := 0;
  for I := Start1 to 3 do
    Result := Result + I*Scale;
end;
begin
  Calls:=0;
  Scale:=3;
  N:=Run;
  Writeln('up ',N,' ',Calls,' ',Scale);
  Calls:=0;
  Scale:=3;
  N:=Down;
  Writeln('down ',N,' ',Calls,' ',Scale);
  Calls:=0;
  Scale:=3;
  N:=SideStart;
  Writeln('start ',N,' ',Calls,' ',Scale);
end.
