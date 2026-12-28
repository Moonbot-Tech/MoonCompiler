{ macOS ARM64 public C ABI declarations. }
unit Posix.Poll;
{$mode delphi}{$H+}{$packrecords c}
{$if not (defined(DARWIN) and defined(CPUAARCH64) and not defined(IOS) and not defined(IPHONESIM))}{$fatal This binding requires macOS ARM64}{$endif}
interface
uses ctypes;
type
  pollfd = record
    fd: cint;
    events, revents: cshort;
  end;
  Ppollfd = ^pollfd;
  nfds_t = cuint;
const
  POLLIN = $001;
  POLLPRI = $002;
  POLLOUT = $004;
  POLLERR = $008;
  POLLHUP = $010;
  POLLNVAL = $020;
function poll(FDs: Ppollfd; Count: nfds_t; Timeout: cint): cint; cdecl; external 'c';
implementation

end.
