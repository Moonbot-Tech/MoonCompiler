{ macOS ARM64 public C ABI declarations. }
unit Posix.ArpaInet;
{$mode delphi}{$H+}{$packrecords c}
{$if not (defined(DARWIN) and defined(CPUAARCH64) and not defined(IOS) and not defined(IPHONESIM))}{$fatal This binding requires macOS ARM64}{$endif}
interface
uses ctypes, Posix.SysTypes, Posix.NetinetIn;
function inet_pton(Family: cint; Text: PAnsiChar; Address: Pointer): cint; cdecl; external 'c';
function inet_ntop(Family: cint; Address: Pointer; Buffer: PAnsiChar; Capacity: socklen_t): PAnsiChar; cdecl; external 'c';
function inet_addr(Text: PAnsiChar): cuint32; cdecl; external 'c';
implementation

end.
