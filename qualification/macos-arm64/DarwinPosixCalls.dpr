program DarwinPosixCalls;
{$mode delphiunicode}
uses SysUtils, ctypes, Posix.SysTypes, Posix.Time, Posix.SysTime, Posix.Errno,
  Posix.Unistd, Posix.Fcntl, Posix.SysStat, Posix.SysMman, Posix.Dlfcn, Posix.Stdio,
  Posix.SysSocket, Posix.NetinetIn, Posix.ArpaInet, Posix.Netdb, Posix.Pthread, Posix.Signal;

procedure Check(B: Boolean; const Msg: string);
begin
  If not B then begin
    WriteLn('FAIL ', Msg, ' errno=', errno);
    Halt(1);
  end;
end;

procedure Files;
var
  A,B: array[0..2047] of AnsiChar;
  F, G: cint;
  M: mode_t;
  Info: _stat;
  T: array[0..1] of timeval;
  Fds: array[0..1] of cint;
  C, D: Byte;
begin
  Check(getcwd(@A,SizeOf(A))<>nil,'getcwd');
  M:=umask($3f);
  umask(M);
  Check(Posix.SysStat.mkdir('sample',$1c0)=0,'mkdir');
  Check(__chdir('sample')=0,'chdir');
  F:=creat('a',$180);
  Check(F>=0,'creat');
  Check(fchmod(F,$180)=0,'fchmod');
  Check(ftruncate(F,123)=0,'ftruncate');
  Check(fsync(F)=0,'fsync');
  G:=dup(F);
  Check(G>=0,'dup');
  Check(dup2(F,G)=G,'dup2');
  Check(__close(G)=0,'close dup');
  Check(__close(F)=0,'close');
  Check(chmod('a',$100)=0,'chmod');
  Check(__rename('a','b')=0,'rename');
  Check(access('b',R_OK)=0,'access');
  FillChar(T,SizeOf(T),0);
  T[0].tv_sec:=1700000000;
  T[1].tv_sec:=1700000001;
  Check(utimes('b',@T[0])=0,'utimes');
  Check(stat('b',@Info)=0,'stat');
  Check((Info.st_size=123) and (Info.st_mtimespec.tv_sec=1700000001),'stat data');
  Check(remove('b')=0,'remove');
  Check(__chdir(@A)=0,'chdir back');
  Check(__rmdir('sample')=0,'rmdir');
  Check(lstat('link',@Info)=0,'lstat');
  Check((Info.st_mode and S_IFMT)=S_IFLNK,'symlink');
  Check((readlink('link',@B,SizeOf(B))=1) and (B[0]='.'),'readlink');
  Check(Posix.Unistd.pipe(@Fds[0])=0,'pipe');
  C:=51;
  Check(__write(Fds[1],@C,1)=1,'pipe write');
  Check((__read(Fds[0],@D,1)=1) and (D=C),'pipe read');
  __close(Fds[0]);
  __close(Fds[1]);
end;

procedure ClockAndIds;
var
  V: timespec;
  Epoch: time_t;
  Calendar: tm;
  Buf: array[0..1023] of AnsiChar;
  Signals: sigset_t;
begin
  Check(getppid>0,'parent');
  Check(getuid=geteuid,'user');
  Check(gethostname(@Buf,SizeOf(Buf))=0,'hostname');
  Check(clock<>-1,'clock');
  Check(clock_getres(CLOCK_MONOTONIC,@V)=0,'clock_getres');
  Check((V.tv_sec>=0) and (V.tv_nsec>=0) and (V.tv_nsec<1000000000),'clock precision');
  V.tv_sec:=0;
  V.tv_nsec:=1000;
  Check(nanosleep(@V,nil)=0,'nanosleep');
  Check(Posix.Unistd.sleep(0)=0,'sleep');
  Check(usleep(1)=0,'usleep');
  tzset;
  Epoch:=1700000000;
  Check(localtime_r(@Epoch,@Calendar)=@Calendar,'localtime');
  Check(mktime(@Calendar)=Epoch,'mktime');
  Check(strftime(@Buf,SizeOf(Buf),'%Y',@Calendar)=4,'strftime');
  Check(AnsiString(PAnsiChar(@Buf))='2023','year');
  Check(sigfillset(@Signals)=0,'sigfillset');
  Check(sigdelset(@Signals,SIGUSR1)=0,'sigdelset');
  Check(sigismember(@Signals,SIGUSR1)=0,'mask');
  Check(sigpending(@Signals)=0,'pending');
  Check(pthread_sigmask(SIG_SETMASK,nil,@Signals)=0,'read thread mask');
  Check(kill(getpid,0)=0,'self existence');
  dlerror;
  Check(dlsym(RTLD_DEFAULT,'missing_moon_probe_77')=nil,'lookup');
  Check(dlerror<>nil,'missing symbol diagnostic');
  __error^:=ENOENT;
  perror('POSIX_MARK');
end;

procedure SharedPage;
var
  N,F: cint;
  Name: UTF8String;
  P,Q: PByte;
begin
  N:=sysconf(29); // _SC_PAGESIZE in the selected SDK
  Check((N>=4096) and (N<=65536),'page size');
  Name:=UTF8Encode('/moonchk'+IntToStr(getpid));
  F:=shm_open(PAnsiChar(Name),O_CREAT or O_EXCL or O_RDWR,cint($180));
  Check(F>=0,'shm_open');
  Check(shm_unlink(PAnsiChar(Name))=0,'shm_unlink');
  Check(ftruncate(F,N)=0,'size shared memory');
  P:=mmap(nil,N,PROT_READ or PROT_WRITE,MAP_SHARED,F,0);
  Check(P<>MAP_FAILED,'map shared page');
  Q:=mmap(nil,N,PROT_READ,MAP_SHARED,F,0);
  Check(Q<>MAP_FAILED,'second map');
  P^:=42;
  Check(msync(P,N,MS_SYNC)=0,'msync');
  Check(mprotect(P,N,PROT_READ)=0,'mprotect');
  Check(mlock(P,N)=0,'mlock');
  Check(Q^=42,'shared byte');
  Check(munlock(P,N)=0,'munlock');
  Check(munmap(P,N)=0,'unmap P');
  Check(munmap(Q,N)=0,'unmap Q');
  Check(__close(F)=0,'shm close');
end;

procedure Loopback(Kind: cint);
var
  A, B, Peer, Opt: cint;
  L: socklen_t;
  Addr, Remote: sockaddr_in;
  Host: array[0..63] of AnsiChar;
  X,Y: Byte;
begin
  A:=socket(AF_INET,Kind,0);
  B:=socket(AF_INET,Kind,0);
  Check((A>=0) and (B>=0),'socket');
  Opt:=1;
  Check(setsockopt(A,SOL_SOCKET,SO_REUSEADDR,@Opt,SizeOf(Opt))=0,'setsockopt');
  L:=SizeOf(Opt);
  Opt:=0;
  Check((getsockopt(A,SOL_SOCKET,SO_REUSEADDR,@Opt,@L)=0) and (Opt<>0),'getsockopt');
  Addr:=Default(sockaddr_in);
  Addr.sin_len:=SizeOf(Addr);
  Addr.sin_family:=AF_INET;
  Addr.sin_port:=htons(0);
  Addr.sin_addr.s_addr:=inet_addr('127.0.0.1');
  Check((Addr.sin_addr.s_addr=htonl(INADDR_LOOPBACK)) and (ntohl(Addr.sin_addr.s_addr)=INADDR_LOOPBACK),'address');
  L:=SizeOf(Addr);
  Check(bind(A,@Addr,L)=0,'bind');
  Check((getsockname(A,@Addr,@L)=0) and (Addr.sin_port<>0),'getsockname');
  Check(getnameinfo(@Addr,L,@Host,SizeOf(Host),nil,0,NI_NUMERICHOST)=0,'getnameinfo');
  Check(AnsiString(PAnsiChar(@Host))='127.0.0.1','local address');
  Check(gai_strerror(EAI_NONAME)<>nil,'resolver error');
  X:=71;
  If Kind=SOCK_STREAM then begin
    Check(listen(A,1)=0,'listen');
    Check(connect(B,@Addr,L)=0,'connect');
    Peer:=accept(A,@Remote,@L);
    Check(Peer>=0,'accept');
    Check(getpeername(B,@Remote,@L)=0,'getpeername');
    Check(Remote.sin_port=Addr.sin_port,'peer port');
    Check(shutdown(Peer,SHUT_WR)=0,'shutdown');
    Check(recv(B,@Y,1,0)=0,'EOF');
    __close(Peer);
  end else begin
    Check(sendto(B,@X,1,0,@Addr,L)=1,'sendto');
    Check(recvfrom(A,@Y,1,0,@Remote,@L)=1,'recvfrom');
    Check(X=Y,'payload');
  end;
  __close(B);
  __close(A);
end;

var
  Mx: pthread_mutex_t;
  Cond: pthread_cond_t;
  Ready: Boolean;

function Notify(P: Pointer): Pointer; cdecl;
begin
  pthread_mutex_lock(@Mx);
  Ready:=True;
  pthread_cond_signal(@Cond);
  pthread_mutex_unlock(@Mx);
  Result:=P;
end;

procedure Conditions;
var
  T: pthread_t;
  Attributes: pthread_attr_t;
  V: timespec;
begin
  Check(pthread_equal(pthread_self,pthread_self)<>0,'self');
  Check(pthread_attr_init(@Attributes)=0,'attributes');
  Check(pthread_attr_setstacksize(@Attributes,1024*1024)=0,'stack size');
  Check(pthread_mutex_init(@Mx,nil)=0,'mutex');
  Check(pthread_cond_init(@Cond,nil)=0,'cond');
  Check(pthread_mutex_lock(@Mx)=0,'lock');
  V:=Default(timespec);
  Check(pthread_cond_timedwait(@Cond,@Mx,@V)=ETIMEDOUT,'timedwait');
  Check(pthread_create(@T,@Attributes,@Notify,nil)=0,'create');
  Check(pthread_attr_destroy(@Attributes)=0,'attr destroy');
  Check(pthread_detach(T)=0,'detach');
  while not Ready do Check(pthread_cond_wait(@Cond,@Mx)=0,'wait');
  Check(pthread_cond_broadcast(@Cond)=0,'broadcast');
  Check(pthread_mutex_unlock(@Mx)=0,'unlock');
  Check(pthread_cond_destroy(@Cond)=0,'cond destroy');
  Check(pthread_mutex_destroy(@Mx)=0,'mutex destroy');
end;

begin
  Files;
  ClockAndIds;
  SharedPage;
  Loopback(SOCK_STREAM);
  Loopback(SOCK_DGRAM);
  Conditions;
  WriteLn('POSIX_EXTRA_PASS');
end.
