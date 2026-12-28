{ macOS ARM64 public C ABI declarations. }
unit Posix.SysTime;
{$mode delphi}{$H+}{$packrecords c}
{$if not (defined(DARWIN) and defined(CPUAARCH64) and not defined(IOS) and not defined(IPHONESIM))}{$fatal This binding requires macOS ARM64}{$endif}
interface
uses ctypes, UnixType, Posix.SysTypes;
type
  timeval = UnixType.timeval;
  Ptimeval = ^timeval;
  timezone = record
    tz_minuteswest, tz_dsttime: cint;
  end;
  Ptimezone = ^timezone;
function gettimeofday(Value: Ptimeval; Zone: Ptimezone): cint; cdecl; external 'c';
function utimes(Path: PAnsiChar; Times: Ptimeval): cint; cdecl; external 'c';
implementation

end.
