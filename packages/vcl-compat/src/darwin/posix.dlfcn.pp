{ macOS ARM64 public C ABI declarations. }
unit Posix.Dlfcn;
{$mode delphi}{$H+}{$packrecords c}
{$if not (defined(DARWIN) and defined(CPUAARCH64) and not defined(IOS) and not defined(IPHONESIM))}{$fatal This binding requires macOS ARM64}{$endif}
interface
uses ctypes;
const
  RTLD_LAZY = 1;
  RTLD_NOW = 2;
  RTLD_NOLOAD = $10;
  RTLD_GLOBAL = 8;
  RTLD_LOCAL = 4;
  RTLD_NODELETE = $80;
  RTLD_DEFAULT = Pointer(-2);
  RTLD_NEXT = Pointer(-1);
function dlopen(Name: PAnsiChar; Flags: cint): Pointer; cdecl; external 'c';
function dlsym(Handle: Pointer; Name: PAnsiChar): Pointer; cdecl; external 'c';
function dlclose(Handle: Pointer): cint; cdecl; external 'c';
function dlerror: PAnsiChar; cdecl; external 'c';
implementation

end.
