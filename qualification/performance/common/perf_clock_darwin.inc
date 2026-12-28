interface

type
  TPerfStamp = record
    WallNs, ThreadCpuNs, ProcessCpuNs: UInt64;
  end;
  TPerfDelta = TPerfStamp;

function BeginPerfStamp: TPerfStamp;
function EndPerfStamp(const Started: TPerfStamp): TPerfDelta;
function PulseReadThreadCpuNs: UInt64;
function PulseReadProcessCpuNs: UInt64;

implementation

const
  CLOCK_UPTIME_RAW = 8;
  CLOCK_PROCESS_CPUTIME_ID = 12;
  CLOCK_THREAD_CPUTIME_ID = 16;

function clock_gettime_nsec_np(Id: LongInt): UInt64; cdecl; external 'c';

function PulseReadThreadCpuNs: UInt64;
begin
  Result := clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID);
end;

function PulseReadProcessCpuNs: UInt64;
begin
  Result := clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID);
end;

function BeginPerfStamp: TPerfStamp;
begin
  Result.ProcessCpuNs := PulseReadProcessCpuNs;
  Result.ThreadCpuNs := PulseReadThreadCpuNs;
  Result.WallNs := clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
end;

function EndPerfStamp(const Started: TPerfStamp): TPerfDelta;
begin
  Result.WallNs := clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - Started.WallNs;
  Result.ThreadCpuNs := PulseReadThreadCpuNs - Started.ThreadCpuNs;
  Result.ProcessCpuNs := PulseReadProcessCpuNs - Started.ProcessCpuNs;
end;
