program StartSaved;
{$ifdef FPC}{$mode delphi}{$endif}{$APPTYPE CONSOLE}{$INLINE OFF}{$Q-}{$R-}
var Fixed: array[0..1] of Int64;
    Dynamic: array of Int64;
    Start, N: Int64;
function Stop3: Int64; {$ifdef FPC}noinline;{$endif}
begin
  Start := 2;
  Result := 3;
end;
function UseDynamic: Int64; {$ifdef FPC}noinline;{$endif}
var I: Int64;
begin
  Result := 0;
  for I := Start to Stop3 do Result := Result + I*Dynamic[0];
end;
function UseFixed: Int64; {$ifdef FPC}noinline;{$endif}
var I: Int64;
begin
  Result := 0;
  for I := Start to Stop3 do Result := Result + I*Fixed[0];
end;
function UseSaved: Int64; {$ifdef FPC}noinline;{$endif}
var I, First: Int64;
begin
  Result := 0;
  First := Start;
  for I := First to Stop3 do Result := Result + I*Dynamic[0];
end;
begin
  SetLength(Dynamic,1);
  Dynamic[0] := 3;
  Fixed[0] := 3;
  Start := 1; N := UseDynamic; Writeln('dynamic ', N);
  Start := 1; N := UseFixed; Writeln('fixed ', N);
  Start := 1; N := UseSaved; Writeln('saved ', N);
end.
