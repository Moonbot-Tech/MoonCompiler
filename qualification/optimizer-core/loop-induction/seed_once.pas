program seed_once;
{$mode delphi}{$Q-}{$R-}
var Calls, Trace, State: LongInt;
    Value: Int64;
function TakeStart: Int64; noinline;
begin
  Inc(Calls);
  Trace:=Trace*10+1;
  Result:=Calls;
end;
function EndThree: Int64; noinline;
begin
  Trace:=Trace*10+2;
  Result:=3;
end;
function ChangeEnd: Int64; noinline;
begin
  State:=2;
  Result:=3;
end;
function OneInduction: Int64; noinline;
var I: Int64;
begin
  Result:=0;
  for I:=TakeStart to EndThree do
    Result:=Result+I*3;
end;
function ContinueInduction: Int64; noinline;
var I: Int64;
begin
  Result:=0;
  for I:=TakeStart to EndThree do begin
    if I=2 then Continue;
    Result:=Result+I*3;
  end;
end;
function TwoInductions: Int64; noinline;
var I: Int64;
begin
  Result:=0;
  for I:=TakeStart to 3 do
    Result:=Result+I*2+I*4;
end;
function MemoryStart: Int64; noinline;
var I: Int64;
begin
  Result:=0;
  for I:=State to ChangeEnd do
    Result:=Result+I*3;
end;
function EmptyLoop: Int64; noinline;
var I: Int64;
begin
  Result:=0;
  for I:=TakeStart to 0 do
    Result:=Result+I*3;
end;
function Plain(Start, Stop, Scale: Int64): Int64; noinline;
var I: Int64;
begin
  Result:=0;
  for I:=Start to Stop do
    Result:=Result+I*Scale;
end;
begin
  Calls:=0;
  Trace:=0;
  Value:=OneInduction;
  Writeln('one ',Value,' ',Calls,' ',Trace);
  Calls:=0;
  Trace:=0;
  Value:=ContinueInduction;
  Writeln('continue ',Value,' ',Calls,' ',Trace);
  Calls:=0;
  Trace:=0;
  Value:=TwoInductions;
  Writeln('two ',Value,' ',Calls);
  State:=1;
  Value:=MemoryStart;
  Writeln('memory ',Value,' ',State);
  Calls:=0;
  Trace:=0;
  Value:=EmptyLoop;
  Writeln('empty ',Value,' ',Calls);
  Writeln('plain ',Plain(1,3,3));
end.
