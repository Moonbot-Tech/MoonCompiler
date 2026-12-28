interface

type
  TPulseCoreCounter = UInt64;
  TPulseMemoryMetrics = record
    Resident, Footprint, PeakFootprint: UInt64;
  end;

procedure PulseStartThreadCoreCounter(out Started: TPulseCoreCounter);
procedure PulseStopThreadCoreCounter(const Started: TPulseCoreCounter);
function PulseReadMemoryMetrics: TPulseMemoryMetrics;

var
  PulseWorkerCpuNs: Int64;

implementation

uses SysUtils, perf_clock;

type
  { Darwin sys/resource.h, rusage_info_v4. Keep the complete buffer, even
    though only resident size and current/lifetime physical footprint are used. }
  TRusageInfo = record
    UUID: array[0..15] of Byte;
    UserTime, SystemTime, PackageWakeups, InterruptWakeups, PageIns, Wired: UInt64;
    Resident, Footprint: UInt64;
    ProcessStartToLogicalWrites: array[9..28] of UInt64;
    PeakFootprint: UInt64;
    InstructionsToRunnableTime: array[30..35] of UInt64;
  end;

function proc_pid_rusage(Pid, Flavor: LongInt; var Info: TRusageInfo): LongInt; cdecl; external 'c';

function PulseReadMemoryMetrics: TPulseMemoryMetrics;
var
  Info: TRusageInfo;
begin
  if proc_pid_rusage(GetProcessID, 4, Info) <> 0 then
    RaiseLastOSError;
  Result.Resident := Info.Resident;
  Result.Footprint := Info.Footprint;
  Result.PeakFootprint := Info.PeakFootprint;
end;

procedure PulseStartThreadCoreCounter(out Started: TPulseCoreCounter);
begin
  Started := PulseReadThreadCpuNs;
end;

procedure PulseStopThreadCoreCounter(const Started: TPulseCoreCounter);
begin
  InterlockedExchangeAdd64(PulseWorkerCpuNs, PulseReadThreadCpuNs - Started);
end;
