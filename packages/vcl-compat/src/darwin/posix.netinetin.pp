{ macOS ARM64 public C ABI declarations. }
unit Posix.NetinetIn;
{$mode delphi}{$H+}{$packrecords c}
{$if not (defined(DARWIN) and defined(CPUAARCH64) and not defined(IOS) and not defined(IPHONESIM))}{$fatal This binding requires macOS ARM64}{$endif}
interface
uses ctypes;
type
  in_addr = record
    s_addr: cuint32;
  end;
  in6_addr = record
    case Byte of
      0: (s6_addr: array[0..15] of cuint8);
      1: (s6_addr16: array[0..7] of cuint16);
      2: (s6_addr32: array[0..3] of cuint32);
  end;
  sockaddr_in = record
    sin_len, sin_family: cuint8;
    sin_port: cuint16;
    sin_addr: in_addr;
    sin_zero: array[0..7] of cuint8;
  end;
  sockaddr_in6 = record
    sin6_len, sin6_family: cuint8;
    sin6_port: cuint16;
    sin6_flowinfo: cuint32;
    sin6_addr: in6_addr;
    sin6_scope_id: cuint32;
  end;
  Pin_addr = ^in_addr;
  Pin6_addr = ^in6_addr;
  Psockaddr_in = ^sockaddr_in;
  Psockaddr_in6 = ^sockaddr_in6;
const
  IPPROTO_IP = 0;
  IPPROTO_TCP = 6;
  IPPROTO_UDP = 17;
  IPPROTO_IPV6 = 41;
  INADDR_ANY = cuint32(0);
  INADDR_LOOPBACK = cuint32($7F000001);
  INADDR_BROADCAST = cuint32($FFFFFFFF);
function htons(Value: cuint16): cuint16; cdecl; external 'c';
function ntohs(Value: cuint16): cuint16; cdecl; external 'c';
function htonl(Value: cuint32): cuint32; cdecl; external 'c';
function ntohl(Value: cuint32): cuint32; cdecl; external 'c';
implementation

end.
