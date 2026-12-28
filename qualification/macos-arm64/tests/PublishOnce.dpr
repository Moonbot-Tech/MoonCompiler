program PublishOnce;
{$mode delphiunicode}
uses cthreads, SysUtils, Classes, SyncObjs;

type
  TReader = class(TThread)
    Received: Integer;
    procedure Execute; override;
  end;

var
  Ready, Price: Integer;
  Worker: TReader;

procedure TReader.Execute;
var
  Started: QWord;
begin
  Started:=GetTickCount64;
  while TInterlocked.CompareExchange(Ready,0,0)=0 do begin
    If GetTickCount64-Started>5000 then Exit;
    ThreadSwitch;
  end;
  Received:=Price;
end;

begin
  Worker:=TReader.Create(False);
  try
    Price:=100;
    TInterlocked.Exchange(Ready,1);
    Worker.WaitFor;
    If (Worker.FatalException<>nil) or (Worker.Received<>100) then Halt(1);
    WriteLn('PUBLISH_ONCE_PASS');
  finally
    Worker.Free;
  end;
end.
