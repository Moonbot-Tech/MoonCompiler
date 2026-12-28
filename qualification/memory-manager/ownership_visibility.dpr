program ownership_visibility;

{$mode delphi}

uses
  SysUtils, Classes;

const
  ItemCount = 4096;
  Rounds = 24;
type
  IState = interface
    procedure SetMark;
  end;

  TState = class(TInterfacedObject, IState)
    Mark: integer;
    procedure SetMark;
    destructor Destroy; override;
  end;

  TWeakState = record
    [Weak] State: IState;
  end;

  TManaged = record
    Mark: integer;
    class operator Finalize(var Value: TManaged);
  end;

  TItems = array of TManaged;
  TWorker = class(TThread)
    procedure Execute; override;
  end;

var
  Local, Peer: array[0..ItemCount-1] of IState;
  WeakStates: array[0..ItemCount-1] of TWeakState;
  First, Second: array[0..ItemCount-1] of TItems;
  Ready, Done: PRTLEvent;
  Destructions, Finalizations: longint;

procedure TState.SetMark;
begin
  Mark := 17;
end;

destructor TState.Destroy;
begin
  if Mark <> 17 then Halt(11);
  InterlockedIncrement(Destructions);
  inherited;
end;

class operator TManaged.Finalize(var Value: TManaged);
begin
  if Value.Mark <> 27 then Halt(12);
  InterlockedIncrement(Finalizations);
end;

procedure TWorker.Execute;
var
  I, Round: integer;
begin
  for Round := 1 to Rounds do
  begin
    RTLEventWaitFor(Ready);
    for I := 0 to ItemCount - 1 do
    begin
      WeakStates[I].State := Peer[I];
      Peer[I].SetMark;
      Peer[I] := nil;
      Second[I][0].Mark := 27;
      Second[I] := nil;
    end;
    RTLEventSetEvent(Done);
  end;
end;

var
  Worker: TWorker;
  Round, I: integer;
begin
  Ready := RTLEventCreate;
  Done := RTLEventCreate;
  Worker := TWorker.Create(false);
  for Round := 1 to Rounds do
  begin
    for I := 0 to ItemCount - 1 do
    begin
      Local[I] := TState.Create;
      Peer[I] := Local[I];
      SetLength(First[I], 1);
      Second[I] := First[I];
    end;
    RTLEventSetEvent(Ready);
    // Release in reverse order. Each side owns a separate reference and
    // the only handoff within the round is the reference count.
    for I := ItemCount - 1 downto 0 do
    begin
      First[I] := nil;
      Local[I] := nil;
    end;
    RTLEventWaitFor(Done);
    for I := 0 to ItemCount - 1 do
      if Assigned(WeakStates[I].State) then Halt(13);
    if (Destructions <> ItemCount * Round) or (Finalizations <> ItemCount * Round) then Halt(14);
  end;
  Worker.WaitFor;
  if Worker.FatalException <> nil then Halt(15);
  Worker.Free;
  RTLEventDestroy(Done);
  RTLEventDestroy(Ready);
  Writeln('OWNERSHIP_VISIBILITY_PASS objects=', Destructions, ' arrays=', Finalizations);
end.
