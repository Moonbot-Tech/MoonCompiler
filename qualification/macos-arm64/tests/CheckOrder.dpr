program CheckOrder;
{$mode delphiunicode}
{$if not defined(MOONCOMPILER_FULLVERSION) or not defined(DARWIN) or not defined(CPUAARCH64)}
  {$fatal Must use MoonCompiler for macOS ARM64}
{$endif}
uses cthreads, cwstring, SysUtils, Classes;
const
  N = 4;
  PerThread = 16384;
  Loops = 150000;
type
  TWorker = class(TThread)
    Id, Bad, Wrong: Integer;
    Mem: array[0..PerThread-1] of PInt64;
    procedure Execute; override;
  end;
  TPadded = record
    V: LongInt;
    Pad: array[0..251] of Byte;
  end;
var
  Workers: array[1..N] of TWorker;
  Gate, Inside, V1, V2: TPadded;

procedure TWorker.Execute;
var I, Old, Local: Integer;
    P: PInt64;
    B: Boolean;
begin
  while InterlockedCompareExchange(Gate.V, 0, 0) = 0 do ThreadSwitch;
  ReadWriteBarrier;
  If not TryStrToBool('True', B) or not B then Inc(Bad);
  If not TryStrToBool('False', B) or B then Inc(Bad);
  for I:=0 to PerThread-1 do begin
    P:=Mem[I];
    If P^<>I+Id*PerThread then Inc(Bad);
    FreeMem(P);
    GetMem(P, 24+((I*7) mod 200));
    P^:=I+Id*PerThread+1;
    Mem[I]:=P;
  end;
  for I:=1 to Loops do begin
    while InterlockedCompareExchange(Inside.V,1,0)<>0 do ThreadSwitch;
    Old:=V1.V;
    Local:=V2.V;
    If Local<>Old then Inc(Wrong);
    V1.V:=Old+1;
    V2.V:=Old+1;
    InterlockedExchange(Inside.V,0);
  end;
end;

var I, J, Failures, Errors: Integer;
    P: PInt64;
begin
  for J:=1 to N do begin
    Workers[J]:=TWorker.Create(True);
    Workers[J].Id:=J;
    for I:=0 to PerThread-1 do begin
      GetMem(P,24+(I mod 200));
      P^:=I+J*PerThread;
      Workers[J].Mem[I]:=P;
    end;
    Workers[J].Start;
  end;
  ReadWriteBarrier;
  InterlockedExchange(Gate.V,1);
  for I:=1 to N*PerThread do begin
    GetMem(P,24+(I mod 200));
    P^:=I;
    FreeMem(P);
  end;
  for J:=1 to N do begin
    Workers[J].WaitFor;
    If Assigned(Workers[J].FatalException) then Halt(12);
    Inc(Failures,Workers[J].Bad);
    Inc(Errors,Workers[J].Wrong);
    for I:=0 to PerThread-1 do begin
      P:=Workers[J].Mem[I];
      If P^<>I+J*PerThread+1 then Inc(Failures);
      FreeMem(P);
    end;
    Workers[J].Free;
  end;
  Writeln('blocks=',2*N*PerThread,' mm_and_bool_errors=',Failures,
          ' counter=',V1.V,' expected=',N*Loops,' mismatches=',Errors);
  If Failures<>0 then Halt(11);
  If (V1.V<>N*Loops) or (V2.V<>N*Loops) or (Errors<>0) then Halt(10);
end.
