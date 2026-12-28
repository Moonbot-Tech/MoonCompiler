program TimedJoin;
{$mode delphi}
uses cthreads;
var
  Ready: LongInt;

function RawWorker(P: Pointer): PtrInt;
begin
  InterlockedExchange(Ready,1);
  Result:=42;
end;

var
  I, Err: LongInt;
  H: TThreadID;
  Code: DWord;
begin
  for I:=1 to 2000 do begin
    Ready:=0;
    H:=BeginThread(@RawWorker,nil);
    If H=TThreadID(0) then Halt(1);
    while InterlockedCompareExchange(Ready,0,0)=0 do ThreadSwitch;
    If WaitForThreadTerminateEx(H,2000,Code,Err)<>twrSignaled then begin
      WriteLn('join ',I,' error ',Err);
      Halt(2);
    end;
    If (Code<>42) or (Err<>0) then Halt(3);
    CloseThread(H);
  end;
end.
