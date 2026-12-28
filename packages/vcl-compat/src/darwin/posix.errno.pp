{ macOS ARM64 public C ABI declarations. }
unit Posix.Errno;
{$mode delphi}{$H+}{$packrecords c}
{$if not (defined(DARWIN) and defined(CPUAARCH64) and not defined(IOS) and not defined(IPHONESIM))}{$fatal This binding requires macOS ARM64}{$endif}
interface
uses ctypes, BaseUnix;
const
  EPERM = BaseUnix.ESysEPERM;
  ENOENT = BaseUnix.ESysENOENT;
  EINTR = BaseUnix.ESysEINTR;
  EIO = BaseUnix.ESysEIO;
  EBADF = BaseUnix.ESysEBADF;
  EAGAIN = BaseUnix.ESysEAGAIN;
  ENOMEM = BaseUnix.ESysENOMEM;
  EACCES = BaseUnix.ESysEACCES;
  EEXIST = BaseUnix.ESysEEXIST;
  ENOTDIR = BaseUnix.ESysENOTDIR;
  EISDIR = BaseUnix.ESysEISDIR;
  EINVAL = BaseUnix.ESysEINVAL;
  EMFILE = BaseUnix.ESysEMFILE;
  ENOSPC = BaseUnix.ESysENOSPC;
  EPIPE = BaseUnix.ESysEPIPE;
  ERANGE = BaseUnix.ESysERANGE;
  ENOSYS = BaseUnix.ESysENOSYS;
  ETIMEDOUT = BaseUnix.ESysETIMEDOUT;
  ECONNREFUSED = BaseUnix.ESysECONNREFUSED;
  EINPROGRESS = BaseUnix.ESysEINPROGRESS;
  EWOULDBLOCK = EAGAIN;
function __error: Pcint; cdecl; external 'c';
function errno: cint; inline;

implementation
function errno: cint;
begin
  Result := __error^;
end;
end.
