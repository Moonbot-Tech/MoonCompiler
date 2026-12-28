{ macOS ARM64 public C ABI declarations. }
unit Posix.Stdio;
{$mode delphi}{$H+}
{$if not (defined(DARWIN) and defined(CPUAARCH64) and not defined(IOS) and not defined(IPHONESIM))}{$fatal This binding requires macOS ARM64}{$endif}
interface
uses ctypes;

{ Delphi's Pascal name keeps System.Rename available to text/typed files. }
function __rename(OldPath, NewPath: PAnsiChar): cint; cdecl; external 'c' name 'rename';
function remove(Path: PAnsiChar): cint; cdecl; external 'c';
procedure perror(MessageText: PAnsiChar); cdecl; external 'c';

implementation
end.
