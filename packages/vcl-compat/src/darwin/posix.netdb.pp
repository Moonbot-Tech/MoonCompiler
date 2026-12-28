{ macOS ARM64 public C ABI declarations. }
unit Posix.Netdb;
{$mode delphi}{$H+}{$packrecords c}
{$if not (defined(DARWIN) and defined(CPUAARCH64) and not defined(IOS) and not defined(IPHONESIM))}{$fatal This binding requires macOS ARM64}{$endif}
interface
uses ctypes, Posix.SysTypes, Posix.SysSocket;
type
  Paddrinfo = ^addrinfo;
  PPaddrinfo = ^Paddrinfo;
  addrinfo = record
    ai_flags, ai_family, ai_socktype, ai_protocol: cint;
    ai_addrlen: socklen_t;
    ai_canonname: PAnsiChar;
    ai_addr: Psockaddr;
    ai_next: Paddrinfo;
  end;
const
  AI_PASSIVE = 1;
  AI_CANONNAME = 2;
  AI_NUMERICHOST = 4;
  AI_NUMERICSERV = $1000;
  AI_ADDRCONFIG = $0400;
  AI_V4MAPPED = $0800;
  AI_ALL = $0100;
  EAI_AGAIN = 2;
  EAI_NONAME = 8;
  EAI_SYSTEM = 11;
  NI_NUMERICHOST = 2;
  NI_NUMERICSERV = 8;
function getaddrinfo(Node, Service: PAnsiChar; Hints: Paddrinfo; Result: PPaddrinfo): cint; cdecl; external 'c';
procedure freeaddrinfo(Info: Paddrinfo); cdecl; external 'c';
function gai_strerror(Code: cint): PAnsiChar; cdecl; external 'c';
function getnameinfo(Address: Psockaddr; Length: socklen_t; Host: PAnsiChar; HostSize: socklen_t; Service: PAnsiChar; ServiceSize: socklen_t; Flags: cint): cint; cdecl; external 'c';
implementation

end.
