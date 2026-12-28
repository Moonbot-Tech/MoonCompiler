program thread_priority_best_effort;
{$APPTYPE CONSOLE}
{$IFDEF FPC}{$mode delphi}{$H+}{$ENDIF}
uses
{$IFDEF UNIX}cthreads, BaseUnix,{$ELSE}Windows,{$ENDIF}
  SysUtils, Classes, SyncObjs;

{$if defined(DARWIN) and defined(CPUAARCH64) and not defined(IOS) and not defined(IPHONESIM)}
{$define DARWIN_ARM64}
type
  TSchedParam = record
    Priority, Reserved: Integer;
  end;
function NativeSchedParam(Thread: TThreadID; out Policy: Integer; out Param: TSchedParam): Integer;
  cdecl; external 'c' name 'pthread_getschedparam';

function NativePriority(Thread: TThreadID): Integer;
var
  Policy: Integer;
  Param: TSchedParam;
begin
  If NativeSchedParam(Thread,Policy,Param)<>0 then raise Exception.Create('pthread_getschedparam');
  Result:=Param.Priority;
end;
{$elseif defined(UNIX)}
function NativeTid: LongInt; cdecl; external 'c' name 'gettid';
function NativeNice(Which, Who: LongInt): LongInt; cdecl; external 'c' name 'getpriority';
{$ENDIF}

type
  TWorker = class(TThread)
    Ready, Finish: TEvent;
    Tid, ActualPriority, Payload, Cleanup, Response: Integer;
    constructor Create;
    destructor Destroy; override;
    procedure Execute; override;
  end;

procedure Check(Value: Boolean; const Text: string);
begin
  If not Value then raise Exception.Create(Text);
end;

constructor TWorker.Create;
begin
  Ready := TEvent.Create(nil, True, False, '');
  Finish := TEvent.Create(nil, True, False, '');
  inherited Create(True);
end;

destructor TWorker.Destroy;
begin
  Finish.SetEvent;
  inherited;
  Ready.Free;
  Finish.Free;
end;

procedure TWorker.Execute;
begin
{$if defined(UNIX) and not defined(DARWIN_ARM64)}
  Tid := NativeTid;
{$ENDIF}
  try
    try
      Payload := 6 * 7;
    finally
      { A refused restoration must not skip application cleanup in finally. }
      Priority := tpNormal;
      Cleanup := Payload + 1;
    end;
    Response := Cleanup * 2;
  finally
{$ifdef DARWIN_ARM64}
    ActualPriority:=NativePriority(ThreadID);
{$elseif defined(UNIX)}
    ActualPriority := NativeNice(0, 0);
{$ELSE}
    ActualPriority := GetThreadPriority(GetCurrentThread);
{$ENDIF}
    Ready.SetEvent;
    Finish.WaitFor(5000);
  end;
end;

var
  Worker: TWorker;
  MainPriority: Integer;
{$if defined(UNIX) and not defined(DARWIN_ARM64)}
  Denied: Boolean;
  Code: Integer;
{$ENDIF}
begin
{$ifdef DARWIN_ARM64}
  MainPriority:=NativePriority(GetCurrentThreadID);
{$elseif defined(UNIX)}
  MainPriority := NativeNice(0, 0);
{$ELSE}
  MainPriority := GetThreadPriority(GetCurrentThread);
{$ENDIF}
  Worker := TWorker.Create;
  try
    Worker.Priority := tpIdle;
    {$ifdef DARWIN_ARM64}
    Check(NativePriority(Worker.ThreadID)=15,'idle priority before start');
    {$endif}
    Worker.Start;
    Check(Worker.Ready.WaitFor(5000) = wrSignaled, 'worker ready');
{$IFDEF STAND_REPORT}
    Writeln('RESTORE payload=', Worker.Payload, ' cleanup=', Worker.Cleanup,
      ' response=', Worker.Response, ' actual=', Worker.ActualPriority);
{$ENDIF}
{$ifdef DARWIN_ARM64}
    Check((Worker.ActualPriority=31) and (Worker.Priority=tpNormal),'normal priority after restoration');
    Check(NativePriority(Worker.ThreadID)=Worker.ActualPriority,'independent native getter');
    Check(not ThreadSetPriority(Worker.ThreadID,17) and (fpGetErrno=ESysEINVAL),'invalid relative priority');
    Check(NativePriority(GetCurrentThreadID)=MainPriority,'main priority unchanged');
{$elseif defined(UNIX)}
    Check(NativeNice(0, Worker.Tid) = Worker.ActualPriority, 'independent native getter');
    Denied := not ThreadSetPriority(Worker.ThreadID, 0);
    Code := fpGetErrno;
    If Denied then begin
      Check((Code = ESysEACCES) or (Code = ESysEPERM), 'native refusal errno');
      Check((Worker.ActualPriority = 19) and (Worker.Priority = tpIdle), 'refused restore keeps actual nice 19');
    end else Check((Worker.ActualPriority = 0) and (Worker.Priority = tpNormal), 'privileged restore reaches nice zero');
    If ParamStr(1) = '--deny' then Check(Denied, 'expected unprivileged refusal');
    If ParamStr(1) = '--allow' then Check(not Denied, 'expected privileged restoration');
    Check(NativeNice(0, 0) = MainPriority, 'main nice unchanged');
{$ELSE}
    Check((Worker.ActualPriority = THREAD_PRIORITY_NORMAL) and (Worker.Priority = tpNormal), 'Windows restoration');
    Check(GetThreadPriority(GetCurrentThread) = MainPriority, 'main priority unchanged');
{$ENDIF}
    Worker.Finish.SetEvent;
    Worker.WaitFor;
    Check(Worker.FatalException = nil, 'restoration must not raise in Execute');
    Check((Worker.Payload = 42) and (Worker.Cleanup = 43) and (Worker.Response = 86), 'cleanup and response must execute');
    Worker.Priority := tpNormal;
  finally
    Worker.Free;
  end;
  Writeln('THREAD_PRIORITY_BEST_EFFORT_OK');
end.
