{ macOS ARM64 public C ABI declarations. }
unit Posix.Signal;
{$mode delphi}{$H+}{$packrecords c}
{$if not (defined(DARWIN) and defined(CPUAARCH64) and not defined(IOS) and not defined(IPHONESIM))}{$fatal This binding requires macOS ARM64}{$endif}
interface
uses ctypes, BaseUnix, Posix.SysTypes;
type
  sigset_t = cuint32;
  Psigset_t = ^sigset_t;
  TSignalHandler = procedure(Signal: cint); cdecl;
  sigaction_t = record
    sa_handler: TSignalHandler;
    sa_mask: sigset_t;
    sa_flags: cint;
  end;
  Psigaction_t = ^sigaction_t;
const
  SIG_BLOCK = 1;
  SIG_UNBLOCK = 2;
  SIG_SETMASK = 3;
  SA_RESTART = 2;
  SIGINT = BaseUnix.SIGINT;
  SIGTERM = BaseUnix.SIGTERM;
  SIGKILL = BaseUnix.SIGKILL;
  SIGPIPE = BaseUnix.SIGPIPE;
  SIGUSR1 = BaseUnix.SIGUSR1;
  SIGUSR2 = BaseUnix.SIGUSR2;
  SIGHUP = BaseUnix.SIGHUP;
  SIGCHLD = BaseUnix.SIGCHLD;
function sigemptyset(Set_: Psigset_t): cint; cdecl; external 'c';
function sigfillset(Set_: Psigset_t): cint; cdecl; external 'c';
function sigaddset(Set_: Psigset_t; Signal: cint): cint; cdecl; external 'c';
function sigdelset(Set_: Psigset_t; Signal: cint): cint; cdecl; external 'c';
function sigismember(Set_: Psigset_t; Signal: cint): cint; cdecl; external 'c';
function sigaction(Signal: cint; Action, OldAction: Psigaction_t): cint; cdecl; external 'c';
function pthread_sigmask(How: cint; NewSet, OldSet: Psigset_t): cint; cdecl; external 'c';
function sigpending(Set_: Psigset_t): cint; cdecl; external 'c';
function kill(PID: pid_t; Signal: cint): cint; cdecl; external 'c';
implementation

end.
