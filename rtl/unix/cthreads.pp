{
    This file is part of the Free Pascal run time library.
    Copyright (c) 2002 by Peter Vreman,
    member of the Free Pascal development team.

    pthreads threading support implementation

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}
{$mode objfpc}
{$ifdef linux}
{ we can combine both compile-time linking and dynamic loading, in order to:
    a) solve a problem on some systems with dynamically loading libpthread if
       it's not linked at compile time
    b) still enabling dynamically checking whether or not certain functions
       are available (could also be implemented via weak linking)
}
{$linklib pthread}
{$define dynpthreads} // Useless on BSD, since they are in libc
{$endif}


{ sem_init is best, since it does not consume any file descriptors.    }
{ sem_open is second best, since it consumes only one file descriptor  }
{ per semaphore.                                                       }
{ If neither is available, pipe is used as fallback, which consumes 2  }
{ file descriptors per semaphore.                                      }

{ Darwin doesn't support nameless semaphores in at least }
{ Mac OS X 10.4.8/Darwin 8.8                             }
{$if not defined(darwin) and not defined(iphonesim)}
{$define has_sem_init}
{$define has_sem_getvalue}
{$else }
{$if defined(darwin) or defined(iphonesim)}
{$define has_sem_open}
{$endif}
{$endif}

{$if defined(linux) or defined(aix) or defined(android)}
{$define has_sem_timedwait}
{$endif}

{$IFNDEF FPC_DOTTEDUNITS}
unit cthreads;
{$ENDIF FPC_DOTTEDUNITS}
interface
{$S-}

{$if defined(linux) and not defined(android)}
{$ifdef FPC_DOTTEDUNITS}
uses LinuxApi;
{$else}
uses Linux;
{$endif}

{ Explicit scheduling access for a live Pascal/pthread handle. The registry
  pins its kernel TID during the call; the caller still owns thread lifetime
  and serialization of scheduling changes. No exception or implicit boost.
  False reports fpGetErrno. A successful set does not prove slice support:
  older kernels may ignore Runtime for SCHED_OTHER; read back at preflight. }
function TryGetCThreadScheduling(ThreadHandle: TThreadID; out Attributes: TSchedAttr): Boolean;
function TrySetCThreadScheduling(ThreadHandle: TThreadID; const Attributes: TSchedAttr): Boolean;
{$endif}

{$ifndef dynpthreads}   // If you have problems compiling this on FreeBSD 5.x
 {$linklib c}           // try adding -Xf
 {$if not defined(Darwin) and not defined(iphonesim) and not defined(Android)}
   {$ifndef haiku}
     {$linklib pthread}
   {$endif haiku}
 {$endif darwin}
{$endif}

{$if defined(Darwin) or defined(iphonesim)}
  {$define dynpthreads}
{$endif darwin}

{$define basicevents_with_pthread_cond}

Procedure SetCThreadManager;

implementation

{$IFDEF FPC_DOTTEDUNITS}
Uses
{$if defined(Linux) and not defined(Android)}
  UnixApi.SysCall,
{$endif}
  UnixApi.Base,
  UnixApi.Unix,
  UnixApi.Types,
  System.InitC
{$ifdef dynpthreads}
  ,UnixApi.Dl
{$endif}
  ;
{$ELSE FPC_DOTTEDUNITS}
Uses
{$if defined(Linux) and not defined(Android)}
  Syscall,
{$endif}
  BaseUnix,
  unix,
  unixtype,
  initc
{$ifdef dynpthreads}
  ,dl
{$endif}
  ;
{$ENDIF FPC_DOTTEDUNITS}

{*****************************************************************************
                             System unit import
*****************************************************************************}

procedure fpc_threaderror; [external name 'FPC_THREADERROR'];

{*****************************************************************************
                             Generic overloaded
*****************************************************************************}

{ Include OS specific parts. }
{$i pthread.inc}

{$if defined(DARWIN) and defined(CPUAARCH64) and not defined(IOS) and not defined(IPHONESIM)}
{$define DARWIN_ARM64}
{$endif}

{$if defined(linux) and not defined(android)}
{$ifdef cpu64}
function EventLibcClock(Id: LongInt; Stamp: PTimeSpec): LongInt;
  cdecl; external 'c' name 'clock_gettime';
function EventLibcErrno: PLongInt; cdecl; external 'c' name '__errno_location';
function EventClock(Id: LongInt; Stamp: PTimeSpec): LongInt; inline;
begin
  Result:=EventLibcClock(Id,Stamp);
  if Result<>0 then fpSetErrno(EventLibcErrno^);
end;
{$else}
function EventClock(Id: LongInt; Stamp: PTimeSpec): LongInt; inline;
begin
  Result:=clock_gettime(Id,Stamp);
end;
{$endif}
{$endif}


Type  PINTRTLEvent = ^TINTRTLEvent;
      TINTRTLEvent = record
        condvar: pthread_cond_t;
        mutex: pthread_mutex_t;
        isset: boolean;
       end;

      TTryWaitResult = (tw_error, tw_semwasunlocked, tw_semwaslocked);

{$if defined(LINUX) and not defined(ANDROID)}
type
  PPriorityThread = ^TPriorityThread;
  TPriorityThread = record
    Next: PPriorityThread;
    Handle: TThreadID;
    Tid: cint;
  end;
  PPriorityState = ^TPriorityState;
  TPriorityState = record
    Threads: PPriorityThread;
    Lock: pthread_mutex_t;
    Ready: pthread_cond_t;
  end;
var
  PriorityState: PPriorityState;
  PriorityOwner: LongInt;
const
  PTHREAD_CANCEL_DISABLE = 1;

{ Keep this storage independent of the Pascal heap: release runs after
  MemoryManager.DoneThread. No glibc-private pthread layout is inspected. }
function priority_alloc(Size: SizeUInt): Pointer; cdecl; external 'c' name 'malloc';
procedure priority_free(P: Pointer); cdecl; external 'c' name 'free';
function priority_gettid: cint;
begin
  Result:=cint(Do_SysCall(syscall_nr_gettid));
end;

function NewPriorityThread: PPriorityThread;
begin
  Result:=priority_alloc(SizeOf(TPriorityThread));
  if Result=nil then RunError(203);
  FillChar(Result^,SizeOf(TPriorityThread),0);
end;

{ Both libc fork and BaseUnix's raw fork inherit our address space. Never
  reuse a parent's kernel TID or initialize over inherited synchronization.
  As with the rest of the Pascal RTL, arbitrary work after a multithreaded
  fork is not supported before exec. A single-threaded child is supported,
  including concurrent first use by native pthreads it creates afterward. }
procedure EnsurePriorityProcess;
var
  Pid, Owner: LongInt;
  Old, Fresh: PPriorityState;
  P, Next: PPriorityThread;
begin
  Pid:=fpGetPid;
  repeat
    Owner:=InterlockedCompareExchange(PriorityOwner,0,0);
    if Owner=Pid then exit;
    if Owner=-Pid then continue;
    if InterlockedCompareExchange(PriorityOwner,-Pid,Owner)=Owner then break;
  until false;
  Old:=PriorityState;
  Fresh:=priority_alloc(SizeOf(TPriorityState));
  if Fresh=nil then RunError(203);
  FillChar(Fresh^,SizeOf(TPriorityState),0);
  if (pthread_mutex_init(@Fresh^.Lock,nil)<>0) or
     (pthread_cond_init(@Fresh^.Ready,nil)<>0) then RunError(203);
  if Old<>nil then begin
    P:=Old^.Threads;
    { The sole thread survives a single-threaded fork, even if another
      newly created native thread is the first to enter this routine. }
    if (P<>nil) and (P^.Next=nil) and (P^.Tid<>0) then begin
      P^.Tid:=Pid;
      Fresh^.Threads:=P;
    end else
      while P<>nil do begin
        Next:=P^.Next;
        priority_free(P);
        P:=Next;
      end;
    { No other thread in this process can use the inherited snapshot. }
    priority_free(Old);
  end;
  PriorityState:=Fresh;
  InterlockedExchange(PriorityOwner,Pid);
end;

{ Called with PriorityState^.Lock held. A parent's newly published entry
  may still be waiting for its child to fill in the native TID. }
function LookupPriorityThread(Handle: TThreadID): PPriorityThread;
begin
  Result:=PriorityState^.Threads;
  while (Result<>nil) and (Result^.Handle<>Handle) do Result:=Result^.Next;
end;

procedure RegisterPriorityThread;
var
  Handle: TThreadID;
  Existing, P: PPriorityThread;
begin
  EnsurePriorityProcess;
  Handle:=TThreadID(pthread_self());
  pthread_mutex_lock(@PriorityState^.Lock);
  Existing:=LookupPriorityThread(Handle);
  pthread_mutex_unlock(@PriorityState^.Lock);
  if Existing<>nil then exit;

  { The creator publishes its child's handle before releasing the lock.
    A live native thread is the only other registrar of its own handle. }
  P:=NewPriorityThread;
  P^.Handle:=Handle;
  P^.Tid:=priority_gettid;
  pthread_mutex_lock(@PriorityState^.Lock);
  P^.Next:=PriorityState^.Threads;
  PriorityState^.Threads:=P;
  pthread_mutex_unlock(@PriorityState^.Lock);
end;

procedure ReleasePriorityThread;
var
  Link: ^PPriorityThread;
  P: PPriorityThread;
  Handle: TThreadID;
begin
  EnsurePriorityProcess;
  { Pthread TLS keys may already have been cleared in any order. }
  Handle:=TThreadID(pthread_self());
  pthread_mutex_lock(@PriorityState^.Lock);
  Link:=@PriorityState^.Threads;
  while (Link^<>nil) and (Link^^.Handle<>Handle) do Link:=@Link^^.Next;
  P:=Link^;
  if P<>nil then Link^:=P^.Next;
  pthread_mutex_unlock(@PriorityState^.Lock);
  priority_free(P);
end;
{ Called with PriorityState^.Lock held; the lock pins Tid through the OS call.
  Thread teardown removes the entry before Linux can recycle its TID. }
function FindPriorityThread(Handle: TThreadID): PPriorityThread;
begin
  repeat
    Result:=LookupPriorityThread(Handle);
    if Result=nil then begin
      fpSetErrno(ESysESRCH);
      exit;
    end;
    if Result^.Tid<>0 then exit;
    pthread_cond_wait(@PriorityState^.Ready,@PriorityState^.Lock);
  until false;
end;
{$endif}

{*****************************************************************************
                             Threadvar support
*****************************************************************************}

    const
      threadvarblocksize : dword = 0;


    var
      TLSKey,
      CleanupKey : pthread_key_t;

{$if defined(LINUX) and defined(CPUX86_64) and not defined(ANDROID)}
    { glibc retains the defining DSO until its last TLS destructor returns. }
    function cxa_thread_atexit_impl(func, obj, dso: pointer): longint; cdecl;
      external 'c' name '__cxa_thread_atexit_impl';
{$endif}

    procedure CInitThreadvar(var offset : dword;size : dword);
      begin
        {$ifdef cpusparc}
        {$define threadvarblocksize_set}
        threadvarblocksize:=align(threadvarblocksize,16);
        {$endif cpusparc}

        {$ifdef cpusparc64}
        {$define threadvarblocksize_set}
        threadvarblocksize:=align(threadvarblocksize,16);
        {$endif cpusparc64}

        {$ifdef cpupowerpc}
        {$define threadvarblocksize_set}
        threadvarblocksize:=align(threadvarblocksize,8);
        {$endif cpupowerc}

        {$ifdef cpui386}
        {$define threadvarblocksize_set}
        threadvarblocksize:=align(threadvarblocksize,8);
        {$endif cpui386}

        {$ifdef cpuarm}
        {$define threadvarblocksize_set}
        threadvarblocksize:=align(threadvarblocksize,4);
        {$endif cpuarm}

        {$ifdef cpum68k}
        {$define threadvarblocksize_set}
        threadvarblocksize:=align(threadvarblocksize,2);
        {$endif cpum68k}

        {$ifdef cpux86_64}
        {$define threadvarblocksize_set}
        threadvarblocksize:=align(threadvarblocksize,16);
        {$endif cpux86_64}

        {$ifdef cpupowerpc64}
        {$define threadvarblocksize_set}
        threadvarblocksize:=align(threadvarblocksize,16);
        {$endif cpupowerpc64}

        {$ifdef cpuaarch64}
        {$define threadvarblocksize_set}
        threadvarblocksize:=align(threadvarblocksize,16);
        {$endif cpuaarch64}

        {$ifdef cpuriscv}
        {$define threadvarblocksize_set}
        threadvarblocksize:=align(threadvarblocksize,16);
        {$endif cpuriscv}

        {$ifdef cpumips}
        {$define threadvarblocksize_set}
        threadvarblocksize:=align(threadvarblocksize,16);
        {$endif cpumips}

        {$ifdef cpuxtensa}
        {$define threadvarblocksize_set}
        threadvarblocksize:=align(threadvarblocksize,16);
        {$endif cpuxtensa}

        {$ifdef cpuloongarch64}
        {$define threadvarblocksize_set}
        threadvarblocksize:=align(threadvarblocksize,16);
        {$endif cpuloongarch64}

        {$ifndef threadvarblocksize_set}
        {$error threadvarblocksize must be set! }
        {$endif threadvarblocksize_set}

        offset:=threadvarblocksize;

        inc(threadvarblocksize,size);
      end;



    procedure CAllocateThreadVars;
      var
        dataindex : pointer;
      begin
{$ifndef FPC_SECTION_THREADVARS}
        { we've to allocate the memory from system  }
        { because the FPC heap management uses      }
        { exceptions which use threadvars but       }
        { these aren't allocated yet ...            }
        { allocate room on the heap for the thread vars }
        DataIndex:=Pointer(Fpmmap(nil,threadvarblocksize,3,MAP_PRIVATE+MAP_ANONYMOUS,-1,0));
        FillChar(DataIndex^,threadvarblocksize,0);
        pthread_setspecific(tlskey,dataindex);
{$endif FPC_SECTION_THREADVARS}
      end;


    procedure CthreadCleanup(p: pointer); cdecl;
    {$ifdef DEBUG_MT}
      var
        s: string[100]; // not an ansistring
{$endif DEBUG_MT}
      begin
{$if defined(LINUX) and defined(CPUX86_64) and not defined(ANDROID)}
        { A library-owned thread or an explicit DoneThread may have already
          released this block. glibc TLS callbacks precede pthread cleanup. }
        if IsLibrary and (pthread_getspecific(tlskey)<>p) then
          exit;
{$endif}
{$ifdef DEBUG_MT}
        s := 'finishing externally started thread'#10;
        fpwrite(0,s[1],length(s));
{$endif DEBUG_MT}
        { Restore tlskey value as it may already have been set to null,
          in which case
            a) DoneThread can't release the memory
            b) accesses to threadvars from DoneThread or anything it
               calls would allocate new threadvar memory
        }
        pthread_setspecific(tlskey,p);
        { clean up }
        DoneThread;
      end;


{$ifdef DARWIN_ARM64}
    { An external pthread can outlive the host's dlclose. Keep one loader
      reference per attached thread. Transfer it to libSystem only once
      DoneThread has finished, so cleanup never returns into an unloaded
      image. Explicit detach/reattach reuses the pending reference. }
    var
      ReleaseKey: pthread_key_t;
    threadvar
      LibraryRef: Pointer;

    function pthread_key_delete(key:pthread_key_t):cint; cdecl; external 'c';
    { Only the argument matters to pthread. Use the actual libSystem
      entry point, never a wrapper returning to this image. }
    procedure LibraryRelease(Handle:Pointer); cdecl; external 'c' name 'dlclose';

    procedure RetainThreadLibrary;
      var
        Info: dl_info;
      begin
        LibraryRef:=pthread_getspecific(ReleaseKey);
        if Assigned(LibraryRef) then
          begin
            if pthread_setspecific(ReleaseKey,nil)<>0 then fpc_threaderror;
          end
        else
          begin
            if dladdr(@CthreadCleanup,@Info)=0 then
              fpc_threaderror;
            LibraryRef:=dlopen(Info.dli_fname,RTLD_NOLOAD or RTLD_LOCAL or RTLD_LAZY);
            if not Assigned(LibraryRef) then
              fpc_threaderror;
          end;
      end;
{$endif}

    procedure RegisterThreadCleanup;
      begin
{$ifdef DARWIN_ARM64}
        if IsLibrary then
          begin
            if IsLibraryFinalizing then exit;
            RetainThreadLibrary;
          end;
{$endif}
{$if defined(LINUX) and defined(CPUX86_64) and not defined(ANDROID)}
        if IsLibrary then
          begin
            if not IsLibraryFinalizing then
              if cxa_thread_atexit_impl(@CthreadCleanup,pthread_getspecific(tlskey),@CthreadCleanup)<>0 then
                RunError(203);
            exit;
          end;
{$endif}
{$ifdef DARWIN_ARM64}
        if pthread_setspecific(CleanupKey,pthread_getspecific(tlskey))<>0 then fpc_threaderror;
{$else}
        pthread_setspecific(CleanupKey,pthread_getspecific(tlskey));
{$endif}
      end;


    procedure HookThread;
      begin
        { Allocate local thread vars, this must be the first thing,
          because the exception management and io depends on threadvars }
        CAllocateThreadVars;
        { we cannot know the stack size of the current thread, so pretend it
          is really large to prevent spurious stack overflow errors }
        InitThread(1000000000);
        { instruct the pthreads system to clean up this thread when it exits.
          Use current tlskey as value so that if tlskey is cleared before
          CleanupKey is called, we still know its value (the order in which
          pthread tls data is zeroed by pthreads is undefined, and under some
          systems the tlskey is cleared first) }
{$if defined(LINUX) and not defined(ANDROID)}
        RegisterPriorityThread;
{$endif}
        RegisterThreadCleanup;
      end;


    function CRelocateThreadvar(offset : dword) : pointer;
      var
        P : Pointer;
      begin
        P:=pthread_getspecific(tlskey);
        { a thread which we did not create? }
        if (P=Nil) then
          begin
            HookThread;
            // If this also goes wrong: bye bye threadvars...
            P:=pthread_getspecific(tlskey);
          end;
        CRelocateThreadvar:=P+Offset;
      end;


    procedure CReleaseThreadVars;
      begin
{$if defined(LINUX) and not defined(ANDROID)}
        ReleasePriorityThread;
{$endif}
{$ifndef FPC_SECTION_THREADVARS}
{$ifdef DARWIN_ARM64}
        if IsLibrary and not IsLibraryFinalizing and Assigned(pthread_getspecific(tlskey)) and Assigned(LibraryRef) then
          if pthread_setspecific(ReleaseKey,LibraryRef)<>0 then fpc_threaderror;
{$endif}
        Fpmunmap(pointer(pthread_getspecific(tlskey)),threadvarblocksize);
{$endif FPC_SECTION_THREADVARS}
        { Explicit DoneThread and destructor cleanup share the same release. }
        pthread_setspecific(tlskey,nil);
        pthread_setspecific(CleanupKey,nil);
      end;

{ Include OS independent Threadvar initialization }



{*****************************************************************************
                            Thread starting
*****************************************************************************}

    type
      pthreadinfo = ^tthreadinfo;
      tthreadinfo = record
        f : tthreadfunc;
        p : pointer;
        stklen : cardinal;
{$if defined(LINUX) and not defined(ANDROID)}
        priority: PPriorityThread;
{$endif}
      end;

    function ThreadMain(param : pointer) : pointer;cdecl;
      var
        ti : tthreadinfo;
{$if defined(LINUX) and not defined(ANDROID)}
        OldCancelState: cint;
{$endif}
        nset: tsigset;
{$if defined(linux) and not defined(FPC_USE_LIBC)}
        nlibcset: tlibc_sigset;
{$endif linux/no FPC_USE_LIBC}
{$ifdef DEBUG_MT}
        // in here, don't use write/writeln before having called
        // InitThread! I wonder if anyone ever debugged these routines,
        // because they will have crashed if DEBUG_MT was enabled!
        // this took me the good part of an hour to figure out
        // why it was crashing all the time!
        // this is kind of a workaround, we simply write(2) to fd 0
        s: string[100]; // not an ansistring
{$endif DEBUG_MT}
      begin
{$if defined(LINUX) and not defined(ANDROID)}
        { InitThread invokes replaceable MM/string-manager callbacks. Publish
          cleanup before any pending cancellation can leave the entry behind. }
        pthread_setcancelstate(PTHREAD_CANCEL_DISABLE,@OldCancelState);
{$endif}
{$ifdef DEBUG_MT}
        s := 'New thread started, initing threadvars'#10;
        fpwrite(0,s[1],length(s));
{$endif DEBUG_MT}
        { unblock all signals we are interested in (may be blocked by }
        { default in new threads on some OSes, see #9073)             }
        fpsigemptyset(nset);
        fpsigaddset(nset,SIGSEGV);
        fpsigaddset(nset,SIGBUS);
        fpsigaddset(nset,SIGFPE);
        fpsigaddset(nset,SIGILL);
{$if defined(linux) and not defined(FPC_USE_LIBC)}
        { sigset_t has a different size for linux/kernel and linux/libc }
        fillchar(nlibcset,sizeof(nlibcset),0);
        if (sizeof(nlibcset)>sizeof(nset)) then
          move(nset,nlibcset,sizeof(nset))
        else
          move(nset,nlibcset,sizeof(nlibcset));
        pthread_sigmask(SIG_UNBLOCK,@nlibcset,nil);
{$else linux}
        pthread_sigmask(SIG_UNBLOCK,@nset,nil);
{$endif linux}
{$if defined(LINUX) and not defined(ANDROID)}
        pthread_mutex_lock(@PriorityState^.Lock);
        pthreadinfo(param)^.priority^.Tid:=priority_gettid;
        pthread_cond_broadcast(@PriorityState^.Ready);
        pthread_mutex_unlock(@PriorityState^.Lock);
{$endif}
        { Allocate thread vars before Pascal exception management and I/O. }
        CAllocateThreadVars;
        { Copy parameter to local data }
{$ifdef DEBUG_MT}
        s := 'New thread started, initialising ...'#10;
        fpwrite(0,s[1],length(s));
{$endif DEBUG_MT}
        ti:=pthreadinfo(param)^;

        { Initialize thread }
        InitThread(ti.stklen);
{$if (defined(LINUX) and not defined(ANDROID)) or defined(DARWIN_ARM64)}
        RegisterThreadCleanup;
{$endif}

        dispose(pthreadinfo(param));
{$if defined(LINUX) and not defined(ANDROID)}
        pthread_setcancelstate(OldCancelState,nil);
{$endif}
        { Start thread function }
{$ifdef DEBUG_MT}
        writeln('Jumping to thread function');
{$endif DEBUG_MT}
        ThreadMain:=pointer(ti.f(ti.p));
        DoneThread;
        pthread_exit(ThreadMain);
      end;


  var
    TLSInitialized : longbool = FALSE;

  Procedure InitCTLS;

  begin
    if (InterLockedExchange(longint(TLSInitialized),ord(true)) = 0) then
      begin
        { We're still running in single thread mode, setup the TLS }
{$ifdef DARWIN_ARM64}
        if pthread_key_create(@TLSKey,nil)<>0 then fpc_threaderror;
{$else}
        pthread_key_create(@TLSKey,nil);
{$endif}
{$if defined(LINUX) and not defined(ANDROID)}
        EnsurePriorityProcess;
{$endif}
        InitThreadVars(@CRelocateThreadvar);
{$if defined(LINUX) and not defined(ANDROID)}
        RegisterPriorityThread;
{$endif}
        { used to clean up threads that we did not create ourselves:
           a) the default value for a key (and hence also this one) in
              new threads is NULL, and if it's still like that when the
              thread terminates, nothing will happen
           b) if it's non-NULL, the destructor routine will be called
              when the thread terminates
         -> we will set it to 1 if the threadvar relocation routine is
            called from a thread we did not create, so that we can
            clean up everything at the end }
{$if defined(LINUX) and defined(CPUX86_64) and not defined(ANDROID)}
        if IsLibrary then
          pthread_key_create(@CleanupKey,nil)
        else
{$endif}
{$ifndef DARWIN_ARM64}
          pthread_key_create(@CleanupKey,@CthreadCleanup);
{$else}
        if pthread_key_create(@CleanupKey,@CthreadCleanup)<>0 then fpc_threaderror;
        if IsLibrary then
          begin
            if pthread_key_create(@ReleaseKey,@LibraryRelease)<>0 then
              fpc_threaderror;
            RegisterThreadCleanup;
          end;
{$endif}
{$if defined(LINUX) and not defined(ANDROID)}
        RegisterThreadCleanup;
{$endif}
      end
  end;

  function CBeginThread(sa : Pointer;stacksize : PtrUInt;
                       ThreadFunction : tthreadfunc;p : pointer;
                       creationFlags : dword; var ThreadId : TThreadId) : TThreadID;
    var
      ti : pthreadinfo;
      thread_attr : pthread_attr_t;
      stack_error, create_error: cint;
    begin
{$ifdef DEBUG_MT}
      writeln('Creating new thread');
{$endif DEBUG_MT}
      { Initialize multithreading if not done }
      if not TLSInitialized then
        InitCTLS;
      if not IsMultiThread then
        begin
          { We're still running in single thread mode, lazy initialize thread support }
           LazyInitThreading;
           IsMultiThread:=true;
        end;

      { the only way to pass data to the newly created thread
        in a MT safe way, is to use the heap }
      new(ti);
      ti^.f:=ThreadFunction;
      ti^.p:=p;
      ti^.stklen:=stacksize;
{$if defined(LINUX) and not defined(ANDROID)}
      EnsurePriorityProcess;
      ti^.priority:=NewPriorityThread;
{$endif}
      { call pthread_create }
{$ifdef DEBUG_MT}
      writeln('Starting new thread');
{$endif DEBUG_MT}
      pthread_attr_init(@thread_attr);
      {$if not defined(HAIKU)and not defined(BEOS) and not defined(ANDROID)}
      {$if defined (solaris) or defined (netbsd) }
      pthread_attr_setinheritsched(@thread_attr, PTHREAD_INHERIT_SCHED);
      {$else not solaris}
      pthread_attr_setinheritsched(@thread_attr, PTHREAD_EXPLICIT_SCHED);
      {$endif not solaris}
      {$ifend}

      // will fail under linux -- apparently unimplemented
      pthread_attr_setscope(@thread_attr, PTHREAD_SCOPE_PROCESS);

      // don't create detached, we need to be able to join (waitfor) on
      // the newly created thread!
      //pthread_attr_setdetachstate(@thread_attr, PTHREAD_CREATE_DETACHED);

{$if defined(LINUX) and not defined(ANDROID)}
      { Publish the handle before the child can enter user code. }
      pthread_mutex_lock(@PriorityState^.Lock);
{$endif}
      stack_error:=0;
      if stacksize<>0 then
        stack_error:=pthread_attr_setstacksize(@thread_attr,stacksize);
      if stack_error=0 then
        create_error:=pthread_create(ppthread_t(@threadid),@thread_attr,@ThreadMain,ti)
      else
        create_error:=stack_error;
      if create_error<>0 then
        begin
{$if defined(LINUX) and not defined(ANDROID)}
          priority_free(ti^.priority);
{$endif}
          threadid := TThreadID(0);
        end
{$if defined(LINUX) and not defined(ANDROID)}
      else begin
        ti^.priority^.Handle:=threadid;
        ti^.priority^.Next:=PriorityState^.Threads;
        PriorityState^.Threads:=ti^.priority;
      end;
      pthread_mutex_unlock(@PriorityState^.Lock)
{$endif}
      ;
      { A replaceable heap callback must not run under the priority lock. }
      if threadid=TThreadID(0) then
        begin
          dispose(ti);
{$if defined(LINUX) and not defined(ANDROID)}
          if stack_error<>0 then
            PThreadCreateFailure.Operation:='pthread_attr_setstacksize'
          else
            PThreadCreateFailure.Operation:='pthread_create';
          PThreadCreateFailure.Code:=create_error;
{$endif}
        end;
      CBeginThread:=threadid;
      pthread_attr_destroy(@thread_attr);
{$ifdef DEBUG_MT}
      writeln('BeginThread returning ',ptrint(CBeginThread));
{$endif DEBUG_MT}
    end;


  procedure CEndThread(ExitCode : DWord);
    begin
      DoneThread;
      pthread_detach(pthread_t(pthread_self()));
      pthread_exit(pointer(ptrint(ExitCode)));
    end;



  function  CSuspendThread (threadHandle : TThreadID) : dword;
    begin
    {  pthread_kill(SIGSTOP) cannot be used, because posix-compliant
       implementations then freeze the entire process instead of only
       the target thread. Suspending a particular thread is not
       supported by posix nor by most *nix implementations, presumably
       because of concerns mentioned in E.4 at
       http://pauillac.inria.fr/~xleroy/linuxthreads/faq.html#E and in
       http://java.sun.com/j2se/1.4.2/docs/guide/misc/threadPrimitiveDeprecation.html
    }
//      result := pthread_kill(threadHandle,SIGSTOP);
      result:=dword(-1);
    end;


  function  CResumeThread  (threadHandle : TThreadID) : dword;
    begin
      result:=dword(-1);
    end;


  procedure sched_yield; cdecl; external 'c' name 'sched_yield';

  procedure CThreadSwitch;  {give time to other threads}
    begin
      { At least on Mac OS X, the pthread_yield_np calls through to this. }
      { Further, sched_yield is in POSIX and supported on FreeBSD 4+,     }
      { Linux, Mac OS X and Solaris, while the thread-specific yield      }
      { routines are called differently everywhere and non-standard.      }
      sched_yield;
    end;


  function  CKillThread (threadHandle : TThreadID) : dword;
    begin
      pthread_detach(pthread_t(threadHandle));
{$ifndef android}
      CKillThread := pthread_cancel(pthread_t(threadHandle));
{$else}
      CKillThread := dword(-1);
{$endif}
    end;

  function CCloseThread (threadHandle : TThreadID) : dword;
    begin
      result:=0;
    end;

{$ifdef DARWIN_ARM64}
function pthread_cond_timedwait_relative_np(Cond: ppthread_cond_t; Mutex: ppthread_mutex_t; Timeout: PTimeSpec): cint;
  cdecl; external 'c';

{ A relative wait cannot jump with wall-clock adjustments. Recompute the
  remaining duration after spurious wakes without restarting the timeout. }
function DarwinWaitUntil(Cond: ppthread_cond_t; Mutex: ppthread_mutex_t; Deadline: QWord): cint;
var
  Remaining: QWord;
  Pause: TTimeSpec;
begin
  Remaining:=clock_gettime_nsec_np(CLOCK_MONOTONIC);
  if Remaining>=Deadline then
    exit(ESysETIMEDOUT);
  Remaining:=Deadline-Remaining;
  Pause.tv_sec:=Remaining div 1000000000;
  Pause.tv_nsec:=Remaining mod 1000000000;
  Result:=pthread_cond_timedwait_relative_np(Cond,Mutex,@Pause);
end;

function pthread_threadid_np(Thread: pthread_t; out Id: QWord): cint; cdecl; external 'c';
function pthread_mach_thread_np(Thread: pthread_t): Cardinal; cdecl; external 'c';
function thread_info(Port: Cardinal; Flavor: cint; Data: Pointer; var Count: Cardinal): cint; cdecl; external 'c';

{ Darwin has no timed pthread_join. Finished and pthread_kill(...,0) can both
  indicate exit before TLS destructors finish. Wait for native termination,
  checking the unique ID in case the Mach port name has already been reused.
  Only pthread_join consumes the joinable thread and returns its exit code. }
function DarwinTimedJoin(Thread: TThreadID; TimeoutMs: Cardinal; Value: PPointer): cint;
const
  THREAD_IDENTIFIER_INFO = 4;
  KERN_INVALID_ARGUMENT = 4;
  KERN_TERMINATED = 37;
  MACH_SEND_INVALID_DEST = $10000003;
var
  Id, Deadline, NowNs: QWord;
  Port, Count: Cardinal;
  Info: record
    ThreadId, ThreadHandle, DispatchQueue: QWord;
  end;
  Pause: TTimeSpec;
begin
  if TimeoutMs<>0 then
    Deadline:=clock_gettime_nsec_np(CLOCK_MONOTONIC)+QWord(TimeoutMs)*1000000;
  Result:=pthread_threadid_np(Thread,Id);
  if Result<>0 then
    exit;
  Port:=pthread_mach_thread_np(Thread);
  repeat
    Count:=SizeOf(Info) div SizeOf(cint);
    Result:=thread_info(Port,THREAD_IDENTIFIER_INFO,@Info,Count);
    if (Result=KERN_TERMINATED) or (Result=MACH_SEND_INVALID_DEST) or
       ((Result=0) and (Info.ThreadId<>Id)) then
      exit(pthread_join(Thread,Value));
    { A dying port can still exist after its thread has been detached
      from it. Retry under the original deadline until termination is
      observable. Never infer permission to block from this error. }
    if (Result<>0) and (Result<>KERN_INVALID_ARGUMENT) then
      exit(ESysEINVAL);
    if TimeoutMs=0 then
      exit(ESysEBUSY);
    NowNs:=clock_gettime_nsec_np(CLOCK_MONOTONIC);
    if NowNs>=Deadline then
      exit(ESysETIMEDOUT);
    Pause.tv_sec:=0;
    if Deadline-NowNs>1000000 then
      Pause.tv_nsec:=1000000
    else
      Pause.tv_nsec:=Deadline-NowNs;
    if (fpNanoSleep(@Pause,nil)<>0) and (fpGetErrno<>ESysEINTR) then
      exit(fpGetErrno);
  until false;
end;
{$endif}

{$if (defined(LINUX) and not defined(ANDROID)) or defined(DARWIN_ARM64)}
  function CWaitForThreadTerminateEx(ThreadHandle: TThreadID; TimeoutMs: Cardinal;
    out ExitCode: DWord; out NativeError: LongInt): TThreadWaitResult;
    var
      Value: Pointer;
{$ifndef DARWIN_ARM64}
      Deadline, Current, Pause: TTimeSpec;
      Remaining: Int64;
{$endif}
    begin
      ExitCode:=0;
      NativeError:=0;
      Result:=twrError;
      if ThreadHandle=TThreadID(0) then
        NativeError:=ESysESRCH
{$ifdef DARWIN_ARM64}
      else if pthread_t(ThreadHandle)=pthread_self() then
{$else}
      else if pthread_equal(pthread_t(ThreadHandle),pthread_self())<>0 then
{$endif}
        NativeError:=ESysEDEADLK
      else if TimeoutMs=High(Cardinal) then
        NativeError:=pthread_join(pthread_t(ThreadHandle),@Value)
{$ifdef DARWIN_ARM64}
      else
        NativeError:=DarwinTimedJoin(ThreadHandle,TimeoutMs,@Value);
{$else}
      else if not Assigned(pthread_tryjoin_np) then
        NativeError:=ESysENOSYS
      else if TimeoutMs=0 then
        NativeError:=pthread_tryjoin_np(pthread_t(ThreadHandle),@Value)
      else
        begin
          if EventClock(CLOCK_MONOTONIC,@Deadline)<>0 then
            begin
              NativeError:=fpGetErrno;
              exit;
            end;
          Inc(Deadline.tv_sec,TimeoutMs div 1000);
          Inc(Deadline.tv_nsec,(TimeoutMs mod 1000)*1000000);
          if Deadline.tv_nsec>=1000000000 then
            begin
              Inc(Deadline.tv_sec);
              Dec(Deadline.tv_nsec,1000000000);
            end;
          NativeError:=ESysENOSYS;
          if Assigned(pthread_clockjoin_np) then
            NativeError:=pthread_clockjoin_np(pthread_t(ThreadHandle),@Value,CLOCK_MONOTONIC,@Deadline);
          if NativeError=ESysENOSYS then
            repeat
              { Older libc: bounded polling, without realtime-clock deadlines or
                another thread/event. Deferred cancellation leaves the join owned. }
              pthread_testcancel;
              NativeError:=pthread_tryjoin_np(pthread_t(ThreadHandle),@Value);
              if NativeError<>ESysEBUSY then
                break;
              if EventClock(CLOCK_MONOTONIC,@Current)<>0 then
                begin
                  NativeError:=fpGetErrno;
                  break;
                end;
              Remaining:=Int64(Deadline.tv_sec-Current.tv_sec)*1000000000+Deadline.tv_nsec-Current.tv_nsec;
              if Remaining<=0 then
                begin
                  NativeError:=ESysETIMEDOUT;
                  break;
                end;
              Pause.tv_sec:=0;
              if Remaining>1000000 then
                Remaining:=1000000;
              Pause.tv_nsec:=Remaining;
              if (fpNanoSleep(@Pause,nil)<>0) and (fpGetErrno<>ESysEINTR) then
                begin
                  NativeError:=fpGetErrno;
                  break;
                end;
            until false;
        end;
{$endif}
      if NativeError=0 then
        begin
          ExitCode:=DWord(PtrUInt(Value));
          Result:=twrSignaled;
        end
      else if (NativeError=ESysETIMEDOUT) or (NativeError=ESysEBUSY) then
        Result:=twrTimeout;
    end;
{$endif}

  function CWaitForThreadTerminate(ThreadHandle: TThreadID; TimeoutMs: LongInt): DWord; {0=no timeout}
    var
      NativeError: LongInt;
{$if (defined(LINUX) and not defined(ANDROID)) or defined(DARWIN_ARM64)}
      Timeout: Cardinal;
    begin
      if TimeoutMs<=0 then
        Timeout:=High(Cardinal)
      else
        Timeout:=TimeoutMs;
      if CWaitForThreadTerminateEx(ThreadHandle,Timeout,Result,NativeError)<>twrSignaled then
        Result:=DWord(-1);
{$else}
      Value: Pointer;
    begin
      NativeError:=pthread_join(pthread_t(ThreadHandle),@Value);
      if NativeError=0 then
        Result:=DWord(PtrUInt(Value))
      else
        Result:=DWord(-1);
{$endif}
      fpSetErrno(NativeError);
    end;

{$if defined(linux) and not defined(android)}
  function AccessCThreadScheduling(ThreadHandle: TThreadID; Attributes: PSchedAttr; WriteAttributes: Boolean): Boolean;
  var
    P: PPriorityThread;
    OldCancelState: cint;
  begin
    Result:=False;
    { Errno may initialize a foreign thread; do this before taking our lock. }
    if pthread_getspecific(tlskey)=nil then HookThread;
    EnsurePriorityProcess;
    pthread_setcancelstate(PTHREAD_CANCEL_DISABLE,@OldCancelState);
    pthread_mutex_lock(@PriorityState^.Lock);
    P:=FindPriorityThread(ThreadHandle);
    if P<>nil then
      if WriteAttributes then
        Result:=sched_setattr(P^.Tid,Attributes,0)=0
      else
        Result:=sched_getattr(P^.Tid,Attributes,SizeOf(TSchedAttr),0)=0;
    pthread_mutex_unlock(@PriorityState^.Lock);
    pthread_setcancelstate(OldCancelState,nil);
  end;

  function TryGetCThreadScheduling(ThreadHandle: TThreadID; out Attributes: TSchedAttr): Boolean;
  begin
    FillChar(Attributes,SizeOf(Attributes),0);
    Result:=AccessCThreadScheduling(ThreadHandle,@Attributes,False);
  end;

  function TrySetCThreadScheduling(ThreadHandle: TThreadID; const Attributes: TSchedAttr): Boolean;
  var
    Copy: TSchedAttr;
  begin
    { The typed wrapper owns exactly one TSchedAttr, not an extensible buffer. }
    if Attributes.Size>SizeOf(TSchedAttr) then
      begin
        fpSetErrno(ESysE2BIG);
        exit(False);
      end;
    { The kernel may write Size back on E2BIG; preserve the caller's const record. }
    Copy:=Attributes;
    Result:=AccessCThreadScheduling(ThreadHandle,@Copy,True);
  end;
{$endif}

{$ifdef DARWIN_ARM64}
  type
    TThreadSchedParam = record
      Priority, Reserved: cint;
    end;
  const
    { Darwin's timeshare priority range is 15..47, centered at 31. }
    NormalThreadPriority = 31;
  function pthread_getschedparam(Thread: pthread_t; out Policy: cint; out Param: TThreadSchedParam): cint;
    cdecl; external 'c';
  function pthread_setschedparam(Thread: pthread_t; Policy: cint; constref Param: TThreadSchedParam): cint;
    cdecl; external 'c';
{$endif}

    function CThreadSetPriority(threadHandle: TThreadID; Prio: longint): boolean;
{$if defined(LINUX) and not defined(ANDROID)}
    var
      P: PPriorityThread;
      OldCancelState: cint;
    begin
      { Linux nice is -20..19, with the opposite ordering to RTL priority. }
      Result:=false;
      if (Prio < -19) or (Prio > 20) then begin
        fpSetErrno(ESysEINVAL);
        exit;
      end;
      { Errno access can initialize a foreign thread: do so outside our lock. }
      if pthread_getspecific(tlskey)=nil then HookThread;
      EnsurePriorityProcess;
      pthread_setcancelstate(PTHREAD_CANCEL_DISABLE,@OldCancelState);
      pthread_mutex_lock(@PriorityState^.Lock);
      P:=FindPriorityThread(threadHandle);
      if P<>nil then Result:=fpSetPriority(PRIO_PROCESS,P^.Tid,-Prio)=0;
      pthread_mutex_unlock(@PriorityState^.Lock);
      pthread_setcancelstate(OldCancelState,nil);
{$elseif defined(DARWIN_ARM64)}
    var
      Policy, Error: cint;
      Param: TThreadSchedParam;
    begin
      if (Prio < -16) or (Prio > 16) then
        begin
          fpSetErrno(ESysEINVAL);
          exit(False);
        end;
      Error:=pthread_getschedparam(ThreadHandle,Policy,Param);
      if Error=0 then
        begin
          Param.Priority:=NormalThreadPriority+Prio;
          Error:=pthread_setschedparam(ThreadHandle,Policy,Param);
        end;
      Result:=Error=0;
      if not Result then
        fpSetErrno(Error);
{$else}
    begin
      {$Warning ThreadSetPriority needs to be implemented}
      result:=false;
{$endif}
    end;


  function CThreadGetPriority(threadHandle: TThreadID): Integer;
{$if defined(LINUX) and not defined(ANDROID)}
    var
      P: PPriorityThread;
      OldCancelState: cint;
      Raw: cint;
    begin
      Result:=High(Integer);
      { Errno access can initialize a foreign thread: do so outside our lock. }
      if pthread_getspecific(tlskey)=nil then HookThread;
      EnsurePriorityProcess;
      pthread_setcancelstate(PTHREAD_CANCEL_DISABLE,@OldCancelState);
      pthread_mutex_lock(@PriorityState^.Lock);
      P:=FindPriorityThread(threadHandle);
      if P<>nil then begin
        fpSetErrno(0);
        Raw:=fpGetPriority(PRIO_PROCESS,P^.Tid);
        if (Raw<>-1) or (fpGetErrno=0) then
{$ifdef FPC_USE_LIBC}
          Result:=-Raw;
{$else}
          { Linux syscall returns 20-nice, unlike libc getpriority. }
          Result:=Raw-20;
{$endif}
      end;
      pthread_mutex_unlock(@PriorityState^.Lock);
      pthread_setcancelstate(OldCancelState,nil);
{$elseif defined(DARWIN_ARM64)}
    var
      Policy, Error: cint;
      Param: TThreadSchedParam;
    begin
      Error:=pthread_getschedparam(ThreadHandle,Policy,Param);
      if Error<>0 then
        begin
          fpSetErrno(Error);
          exit(High(Integer));
        end;
      Result:=Param.Priority-NormalThreadPriority;
{$else}
    begin
      {$Warning ThreadGetPriority needs to be implemented}
      result:=0;
{$endif}
    end;


  function  CGetCurrentThreadId : TThreadID;
    begin
      CGetCurrentThreadId := TThreadID (pthread_self());
    end;


  procedure CSetThreadDebugNameA(threadHandle: TThreadID; const ThreadName: AnsiString);
{$if defined(Linux) or defined(Android)}
    var
      CuttedName: AnsiString;
{$endif}
    begin
{$if defined(Linux) or defined(Android)}
      if ThreadName = '' then
        Exit;
  {$ifdef dynpthreads}
      if Assigned(pthread_setname_np) then
  {$endif dynpthreads}
      begin
        // length restricted to 16 characters including terminating null byte
        CuttedName:=Copy(ThreadName, 1, 15);
        if threadHandle=TThreadID(-1) then
        begin
          pthread_setname_np(pthread_self(), @CuttedName[1]);
        end
        else
        begin
          pthread_setname_np(pthread_t(threadHandle), @CuttedName[1]);
        end;
      end;
{$elseif defined(Darwin) or defined(iphonesim)}
  {$ifdef dynpthreads}
      if Assigned(pthread_setname_np) then
  {$endif dynpthreads}
      begin
        // only allowed to set from within the thread
        if threadHandle=TThreadID(-1) then
          pthread_setname_np(@ThreadName[1]);
      end;
{$else}
       {$Warning SetThreadDebugName needs to be implemented}
{$endif}
    end;


  procedure CSetThreadDebugNameU(threadHandle: TThreadID; const ThreadName: UnicodeString);
    begin
{$if defined(Linux) or defined(Android)}
  {$ifdef dynpthreads}
      if Assigned(pthread_setname_np) then
  {$endif dynpthreads}
      begin
        CSetThreadDebugNameA(threadHandle, AnsiString(ThreadName));
      end;
{$elseif defined(Darwin) or defined(iphonesim)}
  {$ifdef dynpthreads}
      if Assigned(pthread_setname_np) then
  {$endif dynpthreads}
      begin
        CSetThreadDebugNameA(threadHandle, AnsiString(ThreadName));
      end;
{$else}
       {$Warning SetThreadDebugName needs to be implemented}
{$endif}
    end;


{*****************************************************************************
                          Delphi/Win32 compatibility
*****************************************************************************}

    procedure CInitCriticalSection(var CS);

    var
      MAttr : pthread_mutexattr_t;
      res: longint;
    begin
      res:=pthread_mutexattr_init(@MAttr);
      if res=0 then
        begin
          res:=pthread_mutexattr_settype(@MAttr,longint(_PTHREAD_MUTEX_RECURSIVE));
          if res=0 then
            res := pthread_mutex_init(@CS,@MAttr)
          else
            { No recursive mutex support :/ }
            fpc_threaderror
        end
      else
        res:= pthread_mutex_init(@CS,NIL);
      pthread_mutexattr_destroy(@MAttr);
      if res <> 0 then
        fpc_threaderror;
    end;

    procedure CEnterCriticalSection(var CS);
      begin
         if pthread_mutex_lock(@CS) <> 0 then
           fpc_threaderror
      end;

    function CTryEnterCriticalSection(var CS):longint;
      begin
         if pthread_mutex_Trylock(@CS)=0 then
           result:=1  // succes
         else
           result:=0; // failure
      end;

    procedure CLeaveCriticalSection(var CS);
      begin
         if pthread_mutex_unlock(@CS) <> 0 then
           fpc_threaderror
      end;

    procedure CDoneCriticalSection(var CS);
      begin
         { unlock as long as unlocking works to unlock it if it is recursive
           some Delphi code might call this function with a locked mutex      }
         while pthread_mutex_unlock(@CS)=0 do
           ;

         if pthread_mutex_destroy(@CS) <> 0 then
           fpc_threaderror;
      end;


{*****************************************************************************
                           Semaphore routines
*****************************************************************************}


type
     TPthreadCondition = pthread_cond_t;
     TPthreadMutex = pthread_mutex_t;
     Tbasiceventstate=record
         FCondVar: TPthreadCondition;
{$if defined(Linux) and not defined(Android)}
         FAttr: pthread_condattr_t;
         FClockID: longint;
{$ifend}
         FEventSection: TPthreadMutex;
         FWaiters: longint;
         FIsSet,
         FManualReset,
         FDestroying : Boolean;
        end;
     plocaleventstate = ^tbasiceventstate;
//     peventstate=pointer;

Const
        wrSignaled = 0;
        wrTimeout  = 1;
        wrAbandoned= 2;
        wrError    = 3;

function IntBasicEventCreate(EventAttributes : Pointer; AManualReset,InitialState : Boolean;const Name : ansistring):pEventState;
var
  res   : cint;
begin
  new(plocaleventstate(result));
  plocaleventstate(result)^.FManualReset:=AManualReset;
  plocaleventstate(result)^.FWaiters:=0;
  plocaleventstate(result)^.FDestroying:=False;
  plocaleventstate(result)^.FIsSet:=InitialState;
{$if defined(Linux) and not defined(Android)}
  res := pthread_condattr_init(@plocaleventstate(result)^.FAttr);
  if (res <> 0) then
  begin
    FreeMem(result);
    fpc_threaderror;
  end;

  res := pthread_condattr_setclock(@plocaleventstate(result)^.FAttr, CLOCK_MONOTONIC);
  if res<>0 then
    begin
      pthread_condattr_destroy(@plocaleventstate(result)^.FAttr);
      FreeMem(result);
      fpc_threaderror;
    end;
  plocaleventstate(result)^.FClockID:=CLOCK_MONOTONIC;

  res := pthread_cond_init(@plocaleventstate(result)^.FCondVar, @plocaleventstate(result)^.FAttr);
  if (res <> 0) then
  begin
    pthread_condattr_destroy(@plocaleventstate(result)^.FAttr);
    FreeMem(result);
    fpc_threaderror;
  end;
{$else}
  res := pthread_cond_init(@plocaleventstate(result)^.FCondVar, nil);
  if (res <> 0) then
  begin
    FreeMem(result);
    fpc_threaderror;
  end;
{$ifend}

  res:=pthread_mutex_init(@plocaleventstate(result)^.feventsection,nil);
  if res <> 0 then
    begin
      pthread_cond_destroy(@plocaleventstate(result)^.FCondVar);
{$if defined(Linux) and not defined(Android)}
      pthread_condattr_destroy(@plocaleventstate(result)^.FAttr);
{$ifend}
      FreeMem(result);
      fpc_threaderror;
    end;
end;

procedure Intbasiceventdestroy(state:peventstate);
begin
  { safely mark that we are destroying this event }
  pthread_mutex_lock(@plocaleventstate(state)^.feventsection);
  plocaleventstate(state)^.FDestroying:=true;

  { send a signal to all threads that are waiting }
  pthread_cond_broadcast(@plocaleventstate(state)^.FCondVar);
  pthread_mutex_unlock(@plocaleventstate(state)^.feventsection);

  { now wait until they've finished their business }
  while (plocaleventstate(state)^.FWaiters <> 0) do
    cThreadSwitch;

  { and clean up }
  pthread_cond_destroy(@plocaleventstate(state)^.Fcondvar);
{$if defined(Linux) and not defined(Android)}
  pthread_condattr_destroy(@plocaleventstate(state)^.FAttr);
{$ifend}
  pthread_mutex_destroy(@plocaleventstate(state)^.FEventSection);
  dispose(plocaleventstate(state));
end;


procedure IntbasiceventResetEvent(state:peventstate);
begin
  pthread_mutex_lock(@plocaleventstate(state)^.feventsection);
  plocaleventstate(state)^.fisset:=false;
  pthread_mutex_unlock(@plocaleventstate(state)^.feventsection);
end;

procedure IntbasiceventSetEvent(State: PEventState);
var
  Notify, Manual: Boolean;
begin
  Notify:=False;
  pthread_mutex_lock(@PLocalEventState(State)^.FEventSection);
  if not PLocalEventState(State)^.FIsSet then
    begin
      PLocalEventState(State)^.FIsSet:=True;
      Notify:=PLocalEventState(State)^.FWaiters<>0;
      if Notify then
        begin
          { Destroy must also wait for the notification after mutex release. }
          InterlockedIncrement(PLocalEventState(State)^.FWaiters);
          Manual:=PLocalEventState(State)^.FManualReset;
        end;
    end;
  pthread_mutex_unlock(@PLocalEventState(State)^.FEventSection);
  if Notify then
    begin
      if Manual then pthread_cond_broadcast(@PLocalEventState(State)^.FCondVar)
      else pthread_cond_signal(@PLocalEventState(State)^.FCondVar);
      InterlockedDecrement(PLocalEventState(State)^.FWaiters);
    end;
end;

function IntbasiceventWaitFor(Timeout : Cardinal;state:peventstate;FUseComWait : Boolean=False) : longint;
var
  errres: cint;
  isset: boolean;
{$ifdef DARWIN_ARM64}
  Deadline: QWord;
{$else}
  timespec: ttimespec;
  tnow : timeval;
{$endif}
{$if defined(linux) and not defined(android)}
  Duration: QWord;
{$endif}
begin

  { safely check whether we are being destroyed, if so immediately return. }
  { otherwise (under the same mutex) increase the number of waiters        }
  pthread_mutex_lock(@plocaleventstate(state)^.feventsection);
  if (plocaleventstate(state)^.FDestroying) then
    begin
      pthread_mutex_unlock(@plocaleventstate(state)^.feventsection);
      result := wrAbandoned;
      exit;
    end;
  { not a regular inc() because it may happen simultaneously with the }
  { interlockeddecrement() at the end                                 }
  interlockedincrement(plocaleventstate(state)^.FWaiters);

  errres := 0;
  //Wait without timeout using pthread_cond_wait
  if Timeout = $FFFFFFFF then
    begin
      while (not plocaleventstate(state)^.FIsSet) and (not plocaleventstate(state)^.FDestroying) and (errres=0) do
        errres := pthread_cond_wait(@plocaleventstate(state)^.Fcondvar, @plocaleventstate(state)^.feventsection);
    end
  else if Timeout = 0 then
    errres := ESysETIMEDOUT
  else if not plocaleventstate(state)^.FIsSet then
    begin
{$ifdef DARWIN_ARM64}
      Deadline:=clock_gettime_nsec_np(CLOCK_MONOTONIC)+QWord(Timeout)*1000000;
{$else}
      //Wait with timeout using pthread_cond_timedwait
{$if defined(Linux) and not defined(Android)}
      if EventClock(plocaleventstate(state)^.FClockID, @timespec) <> 0 then
      begin
        Result := Ord(wrError);
        { Match the normal exit order: the last waiter keeps the state alive
          until its mutex has been released. }
        pthread_mutex_unlock(@plocaleventstate(state)^.FEventSection);
        interlockeddecrement(plocaleventstate(state)^.FWaiters);
        Exit;
      end;
      Duration:=WaitDurationUS(Timeout);
      Inc(timespec.tv_sec,Duration div 1000000);
      Inc(timespec.tv_nsec,(Duration mod 1000000)*1000);
{$else}
      // TODO: FIX-ME: Also use monotonic clock for other *nix targets
      fpgettimeofday(@tnow, nil);
      timespec.tv_sec  := tnow.tv_sec + (clong(timeout) div 1000);
      timespec.tv_nsec := ((clong(timeout) mod 1000) * 1000000) + (tnow.tv_usec * 1000);
{$ifend}
      if timespec.tv_nsec >= 1000000000 then
        begin
          inc(timespec.tv_sec);
          dec(timespec.tv_nsec, 1000000000);
        end;
{$endif}
      while (not plocaleventstate(state)^.FDestroying) and
            (not plocaleventstate(state)^.FIsSet) and
            (errres=0) do
{$ifdef DARWIN_ARM64}
        errres:=DarwinWaitUntil(@plocaleventstate(state)^.Fcondvar,@plocaleventstate(state)^.feventsection,Deadline);
{$else}
        errres := pthread_cond_timedwait(@plocaleventstate(state)^.Fcondvar,
                                         @plocaleventstate(state)^.feventsection,
                                         @timespec);
{$endif}
    end;

  isset := plocaleventstate(state)^.FIsSet;

  { if ManualReset=false, reset the event immediately. }
  if (plocaleventstate(state)^.FManualReset=false) then
    plocaleventstate(state)^.FIsSet := false;

  //check the results...
  if plocaleventstate(state)^.FDestroying then
    Result := wrAbandoned
  else
    if IsSet then
      Result := wrSignaled
    else
      begin
        if errres=ESysETIMEDOUT then
          Result := wrTimeout
        else
          Result := wrError;
      end;

  pthread_mutex_unlock(@plocaleventstate(state)^.feventsection);

  { don't put this above the previous pthread_mutex_unlock, because    }
  { otherwise we can get errors in case an object is destroyed between }
  { end of the wait/sleep loop and the signalling above.               }
  { The pthread_mutex_unlock above takes care of the memory barrier    }
  interlockeddecrement(plocaleventstate(state)^.FWaiters);
end;

function intRTLEventCreate: PRTLEvent;

var p:pintrtlevent;

begin
  new(p);
  if not assigned(p) then
    fpc_threaderror;
  if pthread_cond_init(@p^.condvar, nil)<>0 then
    begin
      dispose(p);
      fpc_threaderror;
    end;
  if pthread_mutex_init(@p^.mutex, nil)<>0 then
    begin
      pthread_cond_destroy(@p^.condvar);
      dispose(p);
      fpc_threaderror;
    end;
  p^.isset:=false;
  result:=PRTLEVENT(p);
end;

procedure intRTLEventDestroy(AEvent: PRTLEvent);

var p:pintrtlevent;

begin
  p:=pintrtlevent(aevent);
  pthread_cond_destroy(@p^.condvar);
  pthread_mutex_destroy(@p^.mutex);
  dispose(p);
end;

procedure intRTLEventSetEvent(AEvent: PRTLEvent);
var p:pintrtlevent;

begin
  p:=pintrtlevent(aevent);
  pthread_mutex_lock(@p^.mutex);
  p^.isset:=true;
  pthread_cond_signal(@p^.condvar);
  pthread_mutex_unlock(@p^.mutex);
end;


procedure intRTLEventResetEvent(AEvent: PRTLEvent);
var p:pintrtlevent;

begin
  p:=pintrtlevent(aevent);
  pthread_mutex_lock(@p^.mutex);
  p^.isset:=false;
  pthread_mutex_unlock(@p^.mutex);
end;


procedure intRTLEventWaitFor(AEvent: PRTLEvent);
var p:pintrtlevent;

begin
  p:=pintrtlevent(aevent);
  pthread_mutex_lock(@p^.mutex);
  while not p^.isset do pthread_cond_wait(@p^.condvar, @p^.mutex);
  p^.isset:=false;
  pthread_mutex_unlock(@p^.mutex);
end;

procedure intRTLEventWaitForTimeout(AEvent: PRTLEvent; Timeout: LongInt);
var
  P: PINTRTLEvent;
  ErrRes: cint;
{$ifdef DARWIN_ARM64}
  Deadline: QWord;
{$else}
  Deadline: TTimeSpec;
  NowTime: TimeVal;
{$endif}
  HasLock: Boolean;
{$if defined(linux) and not defined(android)}
  Duration: QWord;
{$endif}
begin
  P:=PINTRTLEvent(AEvent);
  HasLock:=False;
  if Timeout>0 then
    begin
      HasLock:=pthread_mutex_trylock(@P^.Mutex)=0;
      if HasLock then
        if P^.IsSet then
          begin
            P^.IsSet:=False;
            pthread_mutex_unlock(@P^.Mutex);
            Exit;
          end;
      { The deadline precedes a contended lock, so contention consumes the
        original timeout budget. Ready and zero waits do not read a clock. }
{$ifdef DARWIN_ARM64}
      Deadline:=clock_gettime_nsec_np(CLOCK_MONOTONIC)+QWord(Timeout)*1000000;
{$else}
{$if defined(linux) and defined(cpu64) and not defined(android)}
      if EventClock(CLOCK_REALTIME,@Deadline)<>0 then
        begin
          if HasLock then pthread_mutex_unlock(@P^.Mutex);
          Exit;
        end;
{$else}
      fpGetTimeOfDay(@NowTime,nil);
      Deadline.tv_sec:=NowTime.tv_sec;
      Deadline.tv_nsec:=NowTime.tv_usec*1000;
{$endif}
{$if defined(linux) and not defined(android)}
      Duration:=WaitDurationUS(Timeout);
      Inc(Deadline.tv_sec,Duration div 1000000);
      Inc(Deadline.tv_nsec,(Duration mod 1000000)*1000);
{$else}
      Inc(Deadline.tv_sec,Timeout div 1000);
      Inc(Deadline.tv_nsec,(Timeout mod 1000)*1000000);
{$endif}
      if Deadline.tv_nsec>=1000000000 then
        begin
          Inc(Deadline.tv_sec);
          Dec(Deadline.tv_nsec,1000000000);
        end;
{$endif}
    end;
  if not HasLock then pthread_mutex_lock(@P^.Mutex);
  ErrRes:=0;
  while (Timeout>0) and not P^.IsSet and (ErrRes=0) do
{$ifdef DARWIN_ARM64}
    ErrRes:=DarwinWaitUntil(@P^.CondVar,@P^.Mutex,Deadline);
{$else}
    ErrRes:=pthread_cond_timedwait(@P^.CondVar,@P^.Mutex,@Deadline);
{$endif}
  P^.IsSet:=False;
  pthread_mutex_unlock(@P^.Mutex);
end;


type
  threadmethod = procedure of object;


Function CInitThreads : Boolean;

begin
{$ifdef DEBUG_MT}
  Writeln('Entering InitThreads.');
{$endif}
{$ifndef dynpthreads}
  Result:=True;
{$else}
  Result:=LoadPthreads;
{$endif}
  ThreadID := TThreadID (pthread_self());
{$ifdef DEBUG_MT}
  Writeln('InitThreads : ',Result);
{$endif DEBUG_MT}
  // We assume that if you set the thread manager, the application is multithreading.
  InitCTLS;
end;

Function CDoneThreads : Boolean;

begin
{$ifdef DARWIN_ARM64}
  if IsLibraryFinalizing then
    begin
      CReleaseThreadVars;
      pthread_key_delete(ReleaseKey);
      pthread_key_delete(CleanupKey);
      pthread_key_delete(TLSKey);
    end;
{$endif}
{$if defined(LINUX) and defined(CPUX86_64) and not defined(ANDROID)}
  if IsLibraryFinalizing then
    begin
      CReleaseThreadVars;
      pthread_cond_destroy(@PriorityState^.Ready);
      pthread_mutex_destroy(@PriorityState^.Lock);
      priority_free(PriorityState);
      PriorityState:=nil;
      PriorityOwner:=0;
      pthread_key_delete(CleanupKey);
      pthread_key_delete(TLSKey);
    end;
{$endif}
{$ifndef dynpthreads}
  Result:=True;
{$else}
  Result:=UnloadPthreads;
{$endif}
end;


Var
  CThreadManager : TThreadManager;

Procedure SetCThreadManager;

begin
  With CThreadManager do begin
    InitManager            :=@CInitThreads;
    DoneManager            :=@CDoneThreads;
    BeginThread            :=@CBeginThread;
    EndThread              :=@CEndThread;
    SuspendThread          :=@CSuspendThread;
    ResumeThread           :=@CResumeThread;
    KillThread             :=@CKillThread;
    ThreadSwitch           :=@CThreadSwitch;
    CloseThread	           :=@CCloseThread;
    WaitForThreadTerminate :=@CWaitForThreadTerminate;
{$if (defined(LINUX) and not defined(ANDROID)) or defined(DARWIN_ARM64)}
    WaitForThreadTerminateEx:=@CWaitForThreadTerminateEx;
{$endif}
    ThreadSetPriority      :=@CThreadSetPriority;
    ThreadGetPriority      :=@CThreadGetPriority;
    GetCurrentThreadId     :=@CGetCurrentThreadId;
    SetThreadDebugNameA    :=@CSetThreadDebugNameA;
    SetThreadDebugNameU    :=@CSetThreadDebugNameU;
    InitCriticalSection    :=@CInitCriticalSection;
    DoneCriticalSection    :=@CDoneCriticalSection;
    EnterCriticalSection   :=@CEnterCriticalSection;
    TryEnterCriticalSection:=@CTryEnterCriticalSection;
    LeaveCriticalSection   :=@CLeaveCriticalSection;
    InitThreadVar          :=@CInitThreadVar;
    RelocateThreadVar      :=@CRelocateThreadVar;
    AllocateThreadVars     :=@CAllocateThreadVars;
    ReleaseThreadVars      :=@CReleaseThreadVars;
    BasicEventCreate       :=@intBasicEventCreate;
    BasicEventDestroy      :=@intBasicEventDestroy;
    BasicEventResetEvent   :=@intBasicEventResetEvent;
    BasicEventSetEvent     :=@intBasicEventSetEvent;
    BasiceventWaitFor      :=@intBasiceventWaitFor;
    rtlEventCreate         :=@intrtlEventCreate;
    rtlEventDestroy        :=@intrtlEventDestroy;
    rtlEventSetEvent       :=@intrtlEventSetEvent;
    rtlEventResetEvent     :=@intrtlEventResetEvent;
    rtleventWaitForTimeout :=@intrtleventWaitForTimeout;
    rtleventWaitFor        :=@intrtleventWaitFor;
  end;
  SetThreadManager(CThreadManager);
end;


initialization
  if ThreadingAlreadyUsed then
    begin
      writeln('Threading has been used before cthreads was initialized.');
      writeln('Make cthreads one of the first units in your uses clause.');
      runerror(211);
    end;
  SetCThreadManager;
finalization
end.
