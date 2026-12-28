{ macOS ARM64 public C ABI declarations. }
unit Posix.Time;
{$mode delphi}{$H+}{$packrecords c}
{$if not (defined(DARWIN) and defined(CPUAARCH64) and not defined(IOS) and not defined(IPHONESIM))}{$fatal This binding requires macOS ARM64}{$endif}
interface
uses ctypes, UnixType, Posix.SysTypes;
type
  time_t = Posix.SysTypes.time_t;
  Ptime_t = ^time_t;
  timespec = UnixType.timespec;
  Ptimespec = ^timespec;
  tm = record
    tm_sec, tm_min, tm_hour, tm_mday, tm_mon, tm_year, tm_wday, tm_yday, tm_isdst: cint;
    tm_gmtoff: clong;
    tm_zone: PAnsiChar;
  end;
  Ptm = ^tm;
const
  CLOCK_REALTIME = 0;
  CLOCK_MONOTONIC = 6;
  CLOCK_PROCESS_CPUTIME_ID = 12;
  CLOCK_THREAD_CPUTIME_ID = 16;
  CLOCK_MONOTONIC_RAW = 4;
function time(Value: Ptime_t): time_t; cdecl; external 'c';
function clock: clock_t; cdecl; external 'c';
function clock_gettime(ClockID: clockid_t; Value: Ptimespec): cint; cdecl; external 'c';
function clock_getres(ClockID: clockid_t; Value: Ptimespec): cint; cdecl; external 'c';
function nanosleep(Request, Remaining: Ptimespec): cint; cdecl; external 'c';
function localtime_r(Value: Ptime_t; Output: Ptm): Ptm; cdecl; external 'c';
function gmtime_r(Value: Ptime_t; Output: Ptm): Ptm; cdecl; external 'c';
function mktime(Value: Ptm): time_t; cdecl; external 'c';
function timegm(Value: Ptm): time_t; cdecl; external 'c';
procedure tzset; cdecl; external 'c';
function strftime(Output: PAnsiChar; Capacity: size_t; Format: PAnsiChar; Value: Ptm): size_t; cdecl; external 'c';
implementation

end.
