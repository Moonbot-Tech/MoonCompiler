program DarwinUnix;
{$mode objfpc}{$H+}
uses cthreads, SysUtils, BaseUnix, Unix, Termio, IPC, UComplex, Matrix, Real48Utils;

procedure Check(Value: Boolean; const What: string);
begin
  If not Value then raise Exception.CreateFmt('%s failed, errno=%d', [What, fpGetErrNo]);
end;

procedure CheckFiles;
var
  FS: TStatFS;
  St: Stat;
  P: cint;
  Fds: TFDSet;
  B, C: Byte;
begin
  Check(fpStatFS(PAnsiChar('.'), @FS)=0,'statfs');
  Check((FS.bsize>0) and (FS.blocks>=FS.bavail) and (FS.mountpoint[0]='/'),'statfs data');
  Check(fpMkFifo(PAnsiChar('fifo'),$180)=0,'mkfifo');
  P:=fpOpen('fifo',O_RDWR or O_NONBLOCK);
  Check(P>=0,'open fifo');
  Check(fpFStat(P,St)=0,'fstat');
  Check(fpS_ISFIFO(St.st_mode),'fifo type');
  Check(fpLink('fifo','alias')=0,'link');
  Check(fpUnlink('fifo')=0,'unlink');
  Check(fpUnlink('alias')=0,'unlink alias');
  B:=55;
  Check(fpWrite(P,B,1)=1,'write');
  fpFD_ZERO(Fds);
  fpFD_SET(P,Fds);
  Check(fpSelect(P+1,@Fds,nil,nil,500)=1,'select');
  Check((fpRead(P,C,1)=1) and (B=C),'read');
  Check(fpClose(P)=0,'close');
  Check(ExecuteProcess(UTF8Encode(ParamStr(0)),['child'])=17,'child status');
  WriteLn('FILES_OK');
end;

procedure CheckSem;
var
  Id: cint;
  Arg: TSemun;
  Op: TSembuf;
begin
  Id:=semget(IPC_PRIVATE,1,IPC_CREAT or $180);
  Check(Id>=0,'semget');
  Arg:=Default(TSemun);
  try
    Arg.val:=7;
    Check(semctl(Id,0,SEM_SETVAL,Arg)=0,'SETVAL');
    Op:=Default(TSembuf);
    Op.sem_op:=-1;
    Op.sem_flg:=IPC_NOWAIT;
    Check(semop(Id,@Op,1)=0,'semop');
    Check(semctl(Id,0,SEM_GETVAL,Arg)=6,'GETVAL');
  finally
    Check(semctl(Id,0,IPC_RMID,Arg)=0,'remove semaphore');
  end;
  WriteLn('IPC_OK');
end;

procedure CheckTTY;
var
  T: TermIOS;
begin
  Check(TCFlow(0,TCOON)=0,'flow');
  Check(TCFlush(0,TCIOFLUSH)=0,'flush');
  Check(TCSendBreak(0,0)=0,'break');
  Check(TCDrain(0)=0,'drain');
  WriteLn('FLOW_OK');
  Check(TCGetAttr(0,T)=0,'TCGetAttr');
  Check(IsATTY(0)=1,'IsATTY');
  { The parent checks the same PTY via its native terminal interface. }
  T.c_lflag:=T.c_lflag xor ECHO;
  Check(TCSetAttr(0,TCSANOW,T)=0,'TCSetAttr');
  WriteLn('TTY_OK');
end;

var
  V: TVector3_Double;
  R: Real48;
begin
  If ParamStr(1)='child' then Halt(17);
  V.Init(2,3,6);
  Check((V.Squared_Length=49) and (V.Length=7),'matrix');
  Check(CMod(CInit(3,4))=5,'complex');
  R:=Double2Real(-123.25);
  Check(Double(R)=-123.25,'Real48');
  CheckFiles;
  CheckSem;
  CheckTTY;
end.
