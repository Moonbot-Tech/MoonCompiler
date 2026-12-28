{ macOS ARM64 public C ABI declarations. }
unit Posix.Pthread;
{$mode delphi}{$H+}{$packrecords c}
{$if not (defined(DARWIN) and defined(CPUAARCH64) and not defined(IOS) and not defined(IPHONESIM))}{$fatal This binding requires macOS ARM64}{$endif}
interface
uses ctypes, UnixType, Posix.SysTypes, Posix.Time;
type
  pthread_t = Posix.SysTypes.pthread_t;
  Ppthread_t = ^pthread_t;
  pthread_attr_t = UnixType.pthread_attr_t;
  pthread_mutex_t = UnixType.pthread_mutex_t;
  pthread_cond_t = UnixType.pthread_cond_t;
  pthread_mutexattr_t = UnixType.pthread_mutexattr_t;
  pthread_condattr_t = UnixType.pthread_condattr_t;
  Ppthread_attr_t = ^pthread_attr_t;
  Ppthread_mutex_t = ^pthread_mutex_t;
  Ppthread_cond_t = ^pthread_cond_t;
  Ppthread_mutexattr_t = ^pthread_mutexattr_t;
  Ppthread_condattr_t = ^pthread_condattr_t;
  TThreadStart = function(Context: Pointer): Pointer; cdecl;
const
  PTHREAD_MUTEX_NORMAL = 0;
  PTHREAD_MUTEX_RECURSIVE = 2;
  PTHREAD_MUTEX_ERRORCHECK = 1;
function pthread_self: pthread_t; cdecl; external 'c';
function pthread_equal(Left, Right: pthread_t): cint; cdecl; external 'c';
function pthread_create(Thread: Ppthread_t; Attributes: Ppthread_attr_t; Start: TThreadStart; Context: Pointer): cint; cdecl; external 'c';
function pthread_join(Thread: pthread_t; Result: PPointer): cint; cdecl; external 'c';
function pthread_detach(Thread: pthread_t): cint; cdecl; external 'c';
function pthread_attr_init(Attributes: Ppthread_attr_t): cint; cdecl; external 'c';
function pthread_attr_destroy(Attributes: Ppthread_attr_t): cint; cdecl; external 'c';
function pthread_attr_setstacksize(Attributes: Ppthread_attr_t; Size: size_t): cint; cdecl; external 'c';
function pthread_mutex_init(Mutex: Ppthread_mutex_t; Attributes: Ppthread_mutexattr_t): cint; cdecl; external 'c';
function pthread_mutex_destroy(Mutex: Ppthread_mutex_t): cint; cdecl; external 'c';
function pthread_mutex_lock(Mutex: Ppthread_mutex_t): cint; cdecl; external 'c';
function pthread_mutex_trylock(Mutex: Ppthread_mutex_t): cint; cdecl; external 'c';
function pthread_mutex_unlock(Mutex: Ppthread_mutex_t): cint; cdecl; external 'c';
function pthread_mutexattr_init(Attributes: Ppthread_mutexattr_t): cint; cdecl; external 'c';
function pthread_mutexattr_settype(Attributes: Ppthread_mutexattr_t; Kind: cint): cint; cdecl; external 'c';
function pthread_mutexattr_destroy(Attributes: Ppthread_mutexattr_t): cint; cdecl; external 'c';
function pthread_cond_init(Cond: Ppthread_cond_t; Attributes: Ppthread_condattr_t): cint; cdecl; external 'c';
function pthread_cond_destroy(Cond: Ppthread_cond_t): cint; cdecl; external 'c';
function pthread_cond_wait(Cond: Ppthread_cond_t; Mutex: Ppthread_mutex_t): cint; cdecl; external 'c';
function pthread_cond_timedwait(Cond: Ppthread_cond_t; Mutex: Ppthread_mutex_t; Deadline: Ptimespec): cint; cdecl; external 'c';
function pthread_cond_signal(Cond: Ppthread_cond_t): cint; cdecl; external 'c';
function pthread_cond_broadcast(Cond: Ppthread_cond_t): cint; cdecl; external 'c';
implementation

end.
