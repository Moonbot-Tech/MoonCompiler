program ConditionalTrap;
{$mode delphi}{$Q-}{$R+}
uses SysUtils;
var Scale: array of Int64;
    Seen: Int64;
function Sum(Take: Boolean): Int64; noinline;
var I: Int64;
begin
  Result:=0;
  for I:=1 to 3 do
    if Take then Result:=Result+I*Scale[0];
end;
function AfterSeen: Int64; noinline;
var I: Int64;
begin
  Result:=0;
  for I:=1 to 3 do begin
    Seen:=1;
    Result:=Result+I*Scale[0];
  end;
end;
var Value: Int64;
begin
  Scale:=nil;
  Value:=Sum(False);
  Writeln('false ',Value);
  try
    Value:=Sum(True);
  except
    on E: ERangeError do Writeln('true ',E.ClassName);
  end;
  Seen:=0;
  try
    Value:=AfterSeen;
  except
    on E: ERangeError do Writeln('seen ',E.ClassName,'/',Seen);
  end;
  SetLength(Scale,1);
  Scale[0]:=3;
  Writeln('data ',Sum(True));
end.
