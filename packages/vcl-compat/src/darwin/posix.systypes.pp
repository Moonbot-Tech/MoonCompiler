{ macOS ARM64 public C ABI declarations. }
unit Posix.SysTypes;
{$mode delphi}{$H+}{$packrecords c}
{$if not (defined(DARWIN) and defined(CPUAARCH64) and not defined(IOS) and not defined(IPHONESIM))}{$fatal This binding requires macOS ARM64}{$endif}
interface
uses ctypes, UnixType;
type
  size_t = UnixType.size_t;
  ssize_t = UnixType.ssize_t;
  off_t = UnixType.off_t;
  pid_t = UnixType.pid_t;
  uid_t = UnixType.uid_t;
  gid_t = UnixType.gid_t;
  mode_t = UnixType.mode_t;
  dev_t = cint32;
  ino_t = UnixType.ino_t;
  nlink_t = UnixType.nlink_t;
  time_t = UnixType.time_t;
  clock_t = UnixType.clock_t;
  clockid_t = cuint;
  socklen_t = UnixType.socklen_t;
  pthread_t = UnixType.pthread_t;
  Ptime_t = ^time_t;
  Psize_t = ^size_t;
  Psocklen_t = ^socklen_t;

implementation

end.
