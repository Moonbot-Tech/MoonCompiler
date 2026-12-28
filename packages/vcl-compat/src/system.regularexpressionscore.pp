{
    This file is part of the Free Component Library (FCL)
    Copyright (c) 2023 The Free Pascal team

    Delphi-compatible Regular expressions unit.

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}
{
  Note that the original Delphi unit (by Jan Goyvaerts) uses PCRE1,
  but this unit uses PCRE2. The string type depends on how the packages were
  compiled.
}

unit System.RegularExpressionsCore;

{$MODE OBJFPC}
{$H+}

interface

{.$DEFINE USEWIDESTRING} // uncomment if you want to force widestring...

// We cannot detect the char size before the uses clause is parsed, it will return 1, the compiler default.
// So we need a define here, maybe a compiler switch is needed to set the default size (-Sw ?) which would allow to set the default type.
// The detection here is based on the assumption that the dotted units use widestring...
{$IF DEFINED(UNICODERTL) OR DEFINED(MOONCOMPILER_UNICODE_DEFAULT)}
{$DEFINE USEWIDESTRING}
{$ENDIF}

// Determine which pcre2 library to use.
// The native macOS ARM64 SDK includes the same private PCRE2-16 as Win64 and Linux.
// USE_PCRE2_8 can also be forced externally via -dUSE_PCRE2_8.
{$IFNDEF USE_PCRE2_8}
  {$IF defined(DARWIN) and (not defined(CPUAARCH64) or defined(IOS) or defined(IPHONESIM))}
    {$DEFINE USE_PCRE2_8}
  {$ELSE}
    {$IFDEF USEWIDESTRING}
      {$DEFINE USE_PCRE2_16}
    {$ELSE}
      {$DEFINE USE_PCRE2_8}
    {$ENDIF}
  {$ENDIF}
{$ENDIF}

// When strings are wide (UTF-16) but library is 8-bit (UTF-8), we need conversion.
{$IF DEFINED(USEWIDESTRING) AND DEFINED(USE_PCRE2_8)}
  {$DEFINE NEED_UTF_CONVERSION}
{$ENDIF}

uses
{$IFDEF FPC_DOTTEDUNITS}
  System.SysUtils, System.Classes, System.Contnrs, System.CTypes,
  {$IFNDEF CPUWASM}
    {$IFDEF USE_PCRE2_8}
      Api.PCRE2_8
    {$ELSE}
      Moon.Internal.Pcre2
    {$ENDIF},
  {$ELSE}
  wasm.pcrebridge,
  {$ENDIF}
  System.RegularExpressionsConsts;
{$ELSE}
  SysUtils, Classes, Contnrs,ctypes,
  {$IFNDEF CPUWASM}
    {$IFDEF USE_PCRE2_8}
      libpcre2_8
    {$ELSE}
      Moon.Internal.Pcre2
    {$ENDIF},
  {$ELSE}
  wasm.pcrebridge,
  {$ENDIF}
 System.RegularExpressionsConsts;
{$ENDIF}

const
  MAX_SUBEXPRESSIONS = 99;

type
  {$IFDEF USEWIDESTRING}
  TREString = UnicodeString;
  {$ElSE}
  TREString = AnsiString;
  {$ENDIF}
  TREStringDynArray = Array of TREString;

  TPerlRegExOption = (preCaseLess,preMultiLine,preSingleLine,preExtended,preAnchored,preUnGreedy,preNoAutoCapture,
                      preAllowEmptyClass, preAltBSUX, preAltCircumFlex, preAltVerbNames,
                      preDollarEndOnly, preDupNames, preEndAnchored, preFirstLine, preLiteral, preMatchInvalidUTF,
                      preMatchUnsetBackRef, preNeverBackslashC, preNoAutoPossess, preNoDotStarAnchor, preNoStartOptimize,
                      preNoUTFCheck, preUseOffsetLimit);

  TPerlRegExOptions = set of TPerlRegExOption;

  TPerlRegExStateItem = (preNotBOL,preNotEOL,preNotEmpty);
  TPerlRegExState = set of TPerlRegExStateItem;

  TPerlRegExReplaceEvent = procedure(Sender: TObject; var ReplaceWith: TREString) of object;

  { TPerlRegEx }

  TPerlRegEx = class
  Private
    Type
      TTransformation = (tNone,tLowerCase,tUpperCase,tFirstCap,tInitialCap);
      TMatchResult = (mrFound,mrNotFound,mrAfterStop);
    class function TransForm(aTransform: TTransformation; const S: TREString): TREString;
  private
  {$IFDEF USE_PCRE2_16}
    FCode : Ppcre2_code_16;
  {$ELSE}
    FCode : Ppcre2_code_8;
  {$ENDIF}
    FOnMatch: TNotifyEvent;
    FOnReplace: TPerlRegExReplaceEvent;
    FOptions: TPerlRegExOptions;
    FRegEx: TREString;
    FState: TPerlRegExState;
    FStart,
    FStop: Integer;
    FStudied: Boolean;
    FResultVector : Psize_t;
    FResultCount : Cardinal;
    FMatchData : ppcre2_match_data;
    FModifiedSubject,
    FSubject: TREString;
    FSubjectLength : cuint32;
    FNameCount : cuint32;
    FNameTable : PCRE2_SPTR;
    FNameEntrySize : cuint32;
    FReplacement : TREString;
    FStoredGroups: array of TREString;
    FCrLFIsNewLine,
    FIsUtf : Boolean;
  {$IFDEF NEED_UTF_CONVERSION}
    FUTF8Subject : RawByteString;
  {$ENDIF}
    Procedure CheckMatch; inline;
    function DoMatch(Opts: CUInt32): TMatchResult;
    function ExpandReplacement(I: SizeInt): TREString;
    function GetCompiled: Boolean;
    function GetFoundMatch: Boolean; inline;
    function GetGroupCount: Integer;
    procedure CheckGroupIndex(aIndex: Integer); inline;
    function GetGroupLengths(aIndex: Integer): Integer;
    function GetGroupOffsets(aIndex: Integer): Integer;
    function GetGroups(aIndex: Integer): TREString;
    function GetMatchedLength: Integer;
    function GetMatchedOffset: Integer;
    function GetMatchedText: TREString;
    function GetModifiedSubject: TREString;
    function GetNamedGroup(const aName : TREString): TREString;
    procedure GetNamedGroupInfo;
    function GetNames(aIndex : Integer): TREString;
    function GetPCREErrorMsg(ErrorNr: Integer): TREString;
    function GetResultString(aIndex: Integer): TREString;
    function GetStart: Integer;
    function GetStop: Integer;
    function GetSubject: TREString;
    function GetSubjectLeft: TREString;
    function ModifiedPrefixLength: SizeInt;
    function GetSubjectRight: TREString;
    function MakeOptions(aOptions: TPerlRegExOptions): Integer;
    procedure SetOptions(aValue: TPerlRegExOptions);
    procedure SetRegEx(const aValue: TREString);
    procedure SetReplacement(const aValue: TREString);
    procedure SetStart(aValue: Integer);
    procedure SetStop(aValue: Integer);
    procedure SetSubject(const aValue: TREString);
  protected
    procedure FreeCodeData;
    procedure FreeMatchData;
    procedure CleanUp; virtual;
    procedure ClearStoredGroups;
    function FirstOffset : Cardinal;
    function FirstLength : Cardinal;
  public
    constructor Create;
    destructor Destroy; override;
    // Use this to escape special characters.
    class function EscapeRegExChars(const aString: TREString): TREString;
    // Compile the regex.
    procedure Compile;
    // Study regex (may result in faster execution);
    procedure Study;
    // Try to match, starting at beginning. Returns true if a match was found.
    function Match: Boolean;
    // Try to match again, starting previous match end. Returns true if a new match was found.
    function MatchAgain: Boolean;
    // Replace current match in Subject with ComputeReplacement. Returns computed replacement
    function Replace: TREString;
    // Replace all matches in Subject with their ComputeReplacement. Returns true if a match was found.
    function ReplaceAll: Boolean;
    // Compute replacement text.
    function ComputeReplacement: TREString;
    // Store groups for faster access.
    procedure StoreGroups;
    // Index in groups of name.
    function NamedGroup(const aName: TREString): Integer;
    // Split subject TREString based on regex. aStrings will contain everything outside the matches.
    procedure Split(const aStrings: TStrings; aLimit: Integer = 0);
    // Split subject TREString based on regex. Result will contain everything outside the matches.
    function Split(aLimit: Integer = 0) : TREStringDynArray;
    // Split subject TREString based on regex, but include matches in result.
    procedure SplitCapture(const aStrings: TStrings; aLimit: Integer); overload;
    // Split subject TREString based on regex, but include matches in result.
    // if aoffset is > 1 then everything till offset is put in the first TREString.
    procedure SplitCapture(const aStrings: TStrings; aLimit: Integer; aOffset : Integer); overload;
    // Same with result in array
    function SplitCapture(aLimit: Integer; aOffset : Integer) : TREStringDynArray; overload;
    // Was the regex compiled ?
    property Compiled: Boolean read GetCompiled;
    // Match found ?
    property FoundMatch: Boolean read GetFoundMatch;
    // Did study ?
    property Studied: Boolean read FStudied;
    // Fast access, group 0.
    property MatchedText: TREString read GetMatchedText;
    property MatchedLength: Integer read GetMatchedLength;
    property MatchedOffset: Integer read GetMatchedOffset;
    // Minimum search position, 1-based.
    property Start: Integer read GetStart write SetStart;
    // Maximum search position, 1-based.
    property Stop: Integer read GetStop write SetStop;
    property State: TPerlRegExState read FState write FState;
    // Group count.
    property GroupCount: Integer read GetGroupCount;
    // Group Texts. Index 0 - GroupCount. 0 is whole matched text. on original search text.
    property Groups[aIndex: Integer]: TREString read GetGroups;
    // Group lengths & Offsets. Index 0 - GroupCount. 0 is whole matched text, on original search text.
    property GroupLengths[aIndex: Integer]: Integer read GetGroupLengths;
    property GroupOffsets[aIndex: Integer]: Integer read GetGroupOffsets;
    // Named access to groups.
    property NamedGroups[aName : TREString] : TREString Read GetNamedGroup;
    // Names available in current match.
    Property NameCount : Cardinal Read FNameCount;
    Property Names[aIndex : Integer] : TREString Read GetNames;
    // Subject TREString. Will be modified by replace !
    property Subject: TREString read GetModifiedSubject write SetSubject;
    // Original subject TREString. Not modified by replace !
    property OriginalSubject: TREString read FSubject write SetSubject;
    // Left of original subject.
    property SubjectLeft: TREString read GetSubjectLeft;
    // Right of original subject.
    property SubjectRight: TREString read GetSubjectRight;
  public
    // Set options.
    property Options: TPerlRegExOptions read FOptions write SetOptions;
    // The regular expression
    property RegEx: TREString read FRegEx write SetRegEx;
    // The replacement expression.
    property Replacement: TREString read FReplacement write SetReplacement;
    // Called on every match.
    property OnMatch: TNotifyEvent read FOnMatch write FOnMatch;
    // Set this to modify the computed replacement text.
    property OnReplace: TPerlRegExReplaceEvent read FOnReplace write FOnReplace;
  end;


  TRegExStudyOption = (preJIT, preJITPartialHard, preJITPartialSoft);
  TRegExStudyOptions = set of TRegExStudyOption;

  { TPerlRegExList }

  TPerlRegExList = class
  private
    FMatch: TPerlRegEx;
    FList : TFPObjectList;
    FStart : Integer;
    FStop : Integer;
    FSubject : TREString;
    function GetCount: Integer;
    function GetOwnsRegex: Boolean;
    function GetRegEx(aIndex: Integer): TPerlRegEx;
    function GetStart: Integer;
    function GetStop: Integer;
    function GetSubject: TREString;
    procedure SetRegEx(aIndex: Integer; aValue: TPerlRegEx);
    procedure SetStart(aValue: Integer);
    procedure SetStop(aValue: Integer);
    procedure SetSubject(aValue: TREString);
  protected
    procedure UpdateRegEx(const aRegEx: TPerlRegEx);
  public
    constructor Create(OwnsRegex : Boolean);
    destructor Destroy; override;
  public
    function Add(const aRegEx: TPerlRegEx): Integer;
    procedure Clear;
    procedure Delete(aIndex: Integer);
    function IndexOf(const aRegEx: TPerlRegEx): Integer;
    procedure Insert(aIndex: Integer; const aRegEx: TPerlRegEx);
  public
    function Match: Boolean;
    function MatchAgain: Boolean;
    property RegEx[aIndex: Integer]: TPerlRegEx read GetRegEx write SetRegEx;
    property Count: Integer read GetCount;
    property Subject: TREString read GetSubject write SetSubject;
    property Start: Integer read GetStart write SetStart;
    property Stop: Integer read GetStop write SetStop;
    property MatchedRegEx: TPerlRegEx read FMatch;
    Property OwnsRegex : Boolean Read GetOwnsRegex;
  end;

  ERegularExpressionError = class(Exception);

// Todo: move to strutils ?
Function InitialCaps(const S : TREString) : TREString;

implementation

{$IFDEF USE_PCRE2_16}
function GetStrLen(p : PWideChar; len : Integer) : UnicodeString;

var
  L : Integer;

begin
  Result:='';
  L:=StrLen(P);
  if L>Len then
    L:=Len;
  SetLength(Result,L);
  if Len>0 then
    Move(P^,Result[1],L*2);
end;
{$ELSE}
function GetStrLen(p : PAnsiChar; len : Integer) : TREString;

var
  L{$IFDEF NEED_UTF_CONVERSION}, I{$ENDIF} : Integer;

begin
  Result:='';
  L:=StrLen(P);
  if L>Len then
    L:=Len;
  SetLength(Result,L);
  if L>0 then
  {$IFDEF NEED_UTF_CONVERSION}
    // PCRE2 group names are ASCII, widen each byte to WideChar
    for I:=1 to L do
      Result[I]:=WideChar(Ord(P[I-1]));
  {$ELSE}
    Move(P^,Result[1],L);
  {$ENDIF}
end;
{$ENDIF}

{$IFDEF NEED_UTF_CONVERSION}
// Convert a 0-based UnicodeString code-unit offset to a 0-based UTF-8 byte offset.
function CharOffsetToUTF8Offset(const AUTF8: RawByteString; ACharOffset: SizeInt): SizeInt;
var
  Chars, BytePos, Len: SizeInt;
  B: Byte;
begin
  Chars := 0;
  BytePos := 0;
  Len := Length(AUTF8);
  while (BytePos < Len) and (Chars < ACharOffset) do
  begin
    B := Ord(AUTF8[BytePos + 1]);
    if B < $80 then
      Inc(BytePos)
    else if (B and $E0) = $C0 then
      Inc(BytePos, 2)
    else if (B and $F0) = $E0 then
      Inc(BytePos, 3)
    else
    begin
      Inc(BytePos, 4);
      Inc(Chars); // 4-byte UTF-8 = surrogate pair = 2 UTF-16 code units
    end;
    Inc(Chars);
  end;
  Result := BytePos;
end;

// Convert a 0-based UTF-8 byte offset to a 0-based UnicodeString code-unit offset.
function UTF8OffsetToCharOffset(const AUTF8: RawByteString; AByteOffset: SizeInt): SizeInt;
var
  BytePos: SizeInt;
  B: Byte;
begin
  Result := 0;
  BytePos := 0;
  while BytePos < AByteOffset do
  begin
    B := Ord(AUTF8[BytePos + 1]);
    if B < $80 then
      Inc(BytePos)
    else if (B and $E0) = $C0 then
      Inc(BytePos, 2)
    else if (B and $F0) = $E0 then
      Inc(BytePos, 3)
    else
    begin
      Inc(BytePos, 4);
      Inc(Result); // 4-byte sequence = surrogate pair = 2 UTF-16 code units
    end;
    Inc(Result);
  end;
end;
{$ENDIF}

{ TPerlRegEx }


function TPerlRegEx.GetFoundMatch: Boolean;
begin
  Result:=FResultCount>0;
end;

function TPerlRegEx.GetCompiled: Boolean;
begin
  Result:=Assigned(FCode);
end;

procedure TPerlRegEx.CheckMatch;
begin
  if not FoundMatch then
    raise ERegularExpressionError.Create(SRegExMatchRequired);
end;

function TPerlRegEx.GetGroupCount: Integer;
begin
  CheckMatch;
  Result:=FResultCount-1;
end;

procedure TPerlRegEx.CheckGroupIndex(aIndex: Integer);
begin
  CheckMatch;
  if (aIndex<0) or (aIndex>=Integer(FResultCount)) then
    raise ERegularExpressionError.CreateFmt(SRegExIndexOutOfBounds,[aIndex]);
end;

function TPerlRegEx.GetGroupLengths(aIndex: Integer): Integer;
begin
  CheckGroupIndex(aIndex);
  Result:=FResultVector[2*aIndex+1]-FResultVector[2*aIndex];
end;

function TPerlRegEx.GetGroupOffsets(aIndex: Integer): Integer;
begin
  CheckGroupIndex(aIndex);
  { PCRE2_UNSET is not an offset. Delphi exposes an empty group at index 1. }
  if FResultVector[2*aIndex]=High(SizeUInt) then
    Exit(1);
  Result:=FResultVector[2*aIndex]+1;
end;

function TPerlRegEx.GetResultString(aIndex: Integer): TREString;

var
  astart,aLength : Ptrint;

begin
  CheckMatch;
  if (aIndex<0) or (aIndex>=Integer(FResultCount)) then
    Exit('');
  if FResultVector[2*aIndex]=High(SizeUInt) then
    Exit('');
  aStart:=FResultVector[2*aIndex];
  aLength:=FResultVector[2*aIndex+1]-aStart;
  inc(aStart); // 1-based
  Result:=Copy(FSubject,AStart,aLength);
end;

function TPerlRegEx.GetGroups(aIndex: Integer): TREString;

begin
  if Length(FStoredGroups)=0 then
    Exit(GetResultString(aIndex));
  CheckMatch;
  if (aIndex<0) or (aIndex>=Length(FStoredGroups)) then
    Exit('');
  Result:=FStoredGroups[aIndex];
end;

function TPerlRegEx.GetMatchedLength: Integer;

begin
  Result:=GetGroupLengths(0)
end;

function TPerlRegEx.GetMatchedOffset: Integer;
begin
  Result:=GetGroupOffsets(0);
end;

function TPerlRegEx.GetMatchedText: TREString;
begin
  Result:=GetResultString(0)
end;

function TPerlRegEx.GetModifiedSubject: TREString;
begin
  Result:=FModifiedSubject;
end;


function TPerlRegEx.GetNamedGroup(const aName: TREString): TREString;

var
  Idx : integer;

begin
  Result:='';
  Idx:=NamedGroup(aName);
  if Idx<>-1 then
    Result:=Groups[Idx];
end;

function TPerlRegEx.GetStart: Integer;
begin
  Result:=FStart+1;
end;

function TPerlRegEx.GetStop: Integer;
begin
  Result:=FStop+1;
end;

function TPerlRegEx.GetSubject: TREString;
begin
  Result:=FSubject;
end;

function TPerlRegEx.GetSubjectLeft: TREString;
begin
  if not FoundMatch then
    Exit('');
  Result:=Copy(FSubject,1,FResultVector[0]);
end;

function TPerlRegEx.GetSubjectRight: TREString;
var
  SPos : Integer;
begin
  if not FoundMatch then
    Exit(FModifiedSubject);
  SPos:=FResultVector[1]; // 0-based
  Result:=Copy(FSubject,SPos+1,FSubjectLength-SPos);
end;

procedure TPerlRegEx.SetOptions(aValue: TPerlRegExOptions);
begin
  if FOptions=AValue then Exit;
  FOptions:=AValue;
  CleanUp; // Need to reset...
end;

procedure TPerlRegEx.SetRegEx(const aValue: TREString);
begin
  if FRegEx=AValue then Exit;
  FRegEx:=aValue;
  CleanUp;
end;

procedure TPerlRegEx.SetReplacement(const aValue: TREString);
begin
  FReplacement:=AValue;
end;

procedure TPerlRegEx.SetStart(aValue: Integer);
begin
  FStart:=aValue-1;
end;

procedure TPerlRegEx.SetStop(aValue: Integer);
begin
  if FStop=aValue-1 then Exit;
  FStop:=aValue-1;
end;

procedure TPerlRegEx.SetSubject(const aValue: TREString);
begin
  FSubject:=aValue;
  FSubjectLength:=Length(FSubject);
  FModifiedSubject:=aValue;
{$IFDEF NEED_UTF_CONVERSION}
  FUTF8Subject:=UTF8Encode(FSubject);
{$ENDIF}
  FreeMatchData;
  ClearStoredGroups;
  FStart:=0;
  FStop:=Length(FSubject);
end;

procedure TPerlRegEx.CleanUp;
begin
  FreeMatchData;
  FreeCodeData;
  ClearStoredGroups;
end;

procedure TPerlRegEx.ClearStoredGroups;
begin
  SetLength(FStoredGroups,0);
end;

function TPerlRegEx.FirstOffset: Cardinal;
begin
  Result:=FResultVector[0];
end;

function TPerlRegEx.FirstLength: Cardinal;
begin
  Result:=FResultVector[1]-FResultVector[0];
end;

constructor TPerlRegEx.Create;
begin
{$IFNDEF USE_PCRE2_16}
  if not libpcre28loaded then
    Loadlibpcre28;
{$ENDIF}
end;

destructor TPerlRegEx.Destroy;
begin
  CleanUp;
  inherited Destroy;
end;

class function TPerlRegEx.EscapeRegExChars(const aString: TREString): TREString;

Const
  NeedEscape = ['\','[',']','^','$','.','|','?','*','+','-','(',')','{','}','&','<','>'];

var
  I : Integer;
  PSrc,PDest,PStart : PChar;

begin
  Result:='';
  SetLength(Result,2*Length(aString));
  PSrc:=PChar(aString);
  PDest:=PChar(Result);
  PStart:=PDest;
  for I:=1 to Length(aString) do
    begin
    if PSrc^=#0 then
      begin
      PDest^:='\';
      Inc(PDest);
      PDest^:='0';
      end
    else if CharInSet(PSrc^,NeedEscape) then
      begin
      PDest^:='\';
      Inc(PDest);
      PDest^:=PSrc^;
      end
    else
      PDest^:=PSrc^;
    Inc(PSrc);
    Inc(PDest);
    end;
  SetLength(Result,(PDest-PStart));
end;

function TPerlRegEx.MakeOptions(aOptions: TPerlRegExOptions): Integer;

  Procedure AddOption(aOpt : TPerlRegExOption; aValue : cuint32);

  begin
    if aOpt in AOptions then
      Result:=Result or aValue;
  end;

begin
{$IFDEF USE_PCRE2_16}
  // Delphi matches UTF-16 code units by default. (*UTF) explicitly selects
  // scalar-value matching; returned offsets remain UTF-16 code-unit offsets.
  Result:=0;
  if not (preLiteral in aOptions) then
    Result:=PCRE2_UCP;
{$ELSE}
  Result:=PCRE2_UTF;
{$ENDIF}
  AddOption(preCaseLess,PCRE2_CASELESS);
  AddOption(preMultiLine,PCRE2_MULTILINE);
  AddOption(preSingleLine,PCRE2_DOTALL);
  AddOption(preExtended,PCRE2_EXTENDED);
  AddOption(preAnchored,PCRE2_ANCHORED);
  AddOption(preUnGreedy,PCRE2_UNGREEDY);
  AddOption(preNoAutoCapture,PCRE2_NO_AUTO_CAPTURE);
  AddOption(preAllowEmptyClass,PCRE2_ALLOW_EMPTY_CLASS);
  AddOption(preAltBSUX,PCRE2_ALT_BSUX);
  AddOption(preAltCircumFlex,PCRE2_ALT_CIRCUMFLEX);
  AddOption(preAltVerbNames,PCRE2_ALT_VERBNAMES);
  AddOption(preDollarEndOnly,PCRE2_DOLLAR_ENDONLY);
  AddOption(preDupNames,PCRE2_DUPNAMES);
  AddOption(preEndAnchored,PCRE2_ENDANCHORED);
  AddOption(preFirstLine,PCRE2_FIRSTLINE);
  AddOption(preLiteral,PCRE2_LITERAL);
  AddOption(preMatchInvalidUTF,PCRE2_MATCH_INVALID_UTF);
  AddOption(preMatchUnsetBackRef,PCRE2_MATCH_UNSET_BACKREF);
  AddOption(preNeverBackslashC,PCRE2_NEVER_BACKSLASH_C);
  AddOption(preNoAutoPossess,PCRE2_NO_AUTO_POSSESS);
  AddOption(preNoDotStarAnchor,PCRE2_NO_DOTSTAR_ANCHOR);
  AddOption(preNoStartOptimize,PCRE2_NO_START_OPTIMIZE);
  // maybe we should enable by default ?
  AddOption(preNoUTFCheck,PCRE2_NO_UTF_CHECK);
  AddOption(preUseOffsetLimit,PCRE2_USE_OFFSET_LIMIT);
//  AddOption(preUTF,PCRE2_UTF);

end;

function TPerlRegEx.GetPCREErrorMsg(ErrorNr: Integer): TREString;

var
{$IFDEF USE_PCRE2_16}
  Buffer: array[0..255] of WideChar;
{$ELSE}
  Buffer: array[0..255] of AnsiChar;
{$ENDIF}

begin
  FillChar(Buffer,SizeOf(Buffer),0);
  pcre2_get_error_message(ErrorNr,@Buffer,Length(Buffer));
{$IFDEF USE_PCRE2_16}
  Result:=StrPas(PWideChar(@Buffer));
{$ELSE}
  Result:=StrPas(PAnsiChar(@Buffer));
{$ENDIF}
end;

procedure TPerlRegEx.Compile;

var
  ErrorNr: Integer;
  ErrorPos: SizeUInt;
  CompileContext: Pointer;
{$IFDEF NEED_UTF_CONVERSION}
  UTF8Regex: RawByteString;
{$ENDIF}

begin
  if (FRegEx='') then
    raise ERegularExpressionError.CreateRes(@SRegExMissingExpression);
  CleanUp;
  CompileContext:=pcre2_compile_context_create(nil);
  if CompileContext=nil then
    raise EOutOfMemory.Create('Cannot allocate regular expression compile context');
  try
    pcre2_set_newline(CompileContext,PCRE2_NEWLINE_ANY);
{$IFDEF USE_PCRE2_16}
    // Unicode case folding with Delphi's ASCII shorthand character classes.
    if not (preLiteral in FOptions) then
      pcre2_set_compile_extra_options(CompileContext,
        PCRE2_EXTRA_ASCII_BSD or PCRE2_EXTRA_ASCII_BSS or PCRE2_EXTRA_ASCII_BSW);
{$ENDIF}
{$IFDEF NEED_UTF_CONVERSION}
  UTF8Regex:=UTF8Encode(FRegEx);
  FCode:=pcre2_compile(TPCRE2_SPTR8(PAnsiChar(UTF8Regex)),Length(UTF8Regex),MakeOptions(FOptions),@ErrorNr,@ErrorPos,CompileContext);
{$ELSE}
{$IFDEF USE_PCRE2_16}
  FCode:=pcre2_compile_w(PWideChar(FRegEx),Length(FRegEx),MakeOptions(FOptions),@ErrorNr,@ErrorPos,CompileContext);
{$ELSE}
  FCode:=pcre2_compile(TPCRE2_SPTR8(FRegEx),Length(FRegEx),MakeOptions(FOptions),@ErrorNr,@ErrorPos,CompileContext);
{$ENDIF}
{$ENDIF}
  finally
    pcre2_compile_context_free(CompileContext);
  end;
  if (FCode=nil) then
    raise ERegularExpressionError.CreateFmt(SRegExExpressionError,[ErrorPos+1,GetPCREErrorMsg(ErrorNr)]);

end;

procedure TPerlRegEx.Study;
begin

end;

procedure TPerlRegEx.FreeMatchData;

var
  Data : ppcre2_match_data;

begin
  FResultCount:=0;
  FResultVector:=Nil;
  if FMatchData=Nil then exit;
  Data:=FMatchData;
  FMatchData:=Nil;
  pcre2_match_data_free(Data);
end;

procedure TPerlRegEx.FreeCodeData;

var
  {$IFDEF USE_PCRE2_16}
  Data : Ppcre2_code_16;
  {$ELSE}
  Data : Ppcre2_code_8;
  {$ENDIF}

begin
  if (FCode=Nil) then
    exit;
  Data:=FCode;
  FNameCount:=0;
  FNameTable:=nil;
  FCode:=Nil;
  pcre2_code_free(Data);
end;

procedure TPerlRegEx.GetNamedGroupInfo;


begin
  FNameEntrySize:=0;
  FNameTable:=Nil;
  pcre2_pattern_info(
    FCode,                 (* the compiled pattern *)
    PCRE2_INFO_NAMECOUNT,  (* get the number of named substrings *)
    @FNameCount);          (* where to put the answer *)
  if (FNameCount = 0) then
    Exit;
  pcre2_pattern_info(
    FCode,                    (* the compiled pattern *)
    PCRE2_INFO_NAMETABLE,     (* address of the table *)
    @FNameTable);             (* where to put the answer *)
  pcre2_pattern_info(
    FCODE,                       (* the compiled pattern *)
    PCRE2_INFO_NAMEENTRYSIZE, (* size of each entry in the table *)
    @FNameEntrySize);
end;

function TPerlRegEx.GetNames(aIndex : Integer): TREString;
var
  Ptr : PCRE2_SPTR;
  I : Integer;

begin
  Ptr:=FNameTable;
  if (aIndex<0) or (aIndex>=FNameCount) then
    Raise ERegularExpressionError.CreateFmt(SErrInvalidNameIndex,[aIndex,FNameCount]);
  for i:=0 to aIndex-1 do
    Inc(Ptr,FNameEntrySize);
{$IFDEF USE_PCRE2_16}
  Result:=GetStrLen((Ptr+1),FNameEntrySize-2);
{$ELSE}
  Result:=GetStrLen((Ptr+2),FNameEntrySize-3);
{$ENDIF}
end;

function TPerlRegEx.Match: Boolean;

var
  newline,option_bits : cuint32;

begin
  Result:=False;
  ClearStoredGroups;
  if not Compiled then
    Compile;
  if FMatchData=nil then begin
  FMatchData:=pcre2_match_data_create_from_pattern(FCode,Nil);
  if FMatchData=nil then
    raise EOutOfMemory.Create('Cannot allocate regular expression match data');
  end;
  Result:=DoMatch(0)=mrFound;
  if Result  then
    begin
    pcre2_pattern_info(FCode,PCRE2_INFO_ALLOPTIONS, @option_bits);
    FIsUtf:=((option_bits and PCRE2_UTF) <> 0);
    pcre2_pattern_info(FCode,PCRE2_INFO_NEWLINE,@newline);
    FCrLFIsNewLine:= (newline=PCRE2_NEWLINE_ANY) or
                     (newline=PCRE2_NEWLINE_CRLF) or
                     (newline=PCRE2_NEWLINE_ANYCRLF);
    end;
end;


function TPerlRegEx.DoMatch(Opts : CUInt32): TMatchResult;

var
  len,rc : cInt;
  S : TREString;
{$IFDEF NEED_UTF_CONVERSION}
  UTF8Start : SizeInt;
  I : Integer;
{$ENDIF}

begin
  Result:=mrNotFound;
  if preNotBOL in FState then Opts:=Opts or PCRE2_NOTBOL;
  if preNotEOL in FState then Opts:=Opts or PCRE2_NOTEOL;
  if preNotEmpty in FState then Opts:=Opts or PCRE2_NOTEMPTY;
{$IFDEF NEED_UTF_CONVERSION}
  UTF8Start:=CharOffsetToUTF8Offset(FUTF8Subject, FStart);
  rc:=pcre2_match(
    FCode,                           (* the compiled pattern *)
    TPCRE2_SPTR8(PAnsiChar(FUTF8Subject)), (* UTF-8 encoded subject *)
    Length(FUTF8Subject),            (* byte length of UTF-8 subject *)
    UTF8Start,                       (* start offset in UTF-8 bytes *)
    Opts,                            (* default options *)
    FMatchData,                      (* block for storing the result *)
    Nil);
{$ELSE}
{$IFDEF USE_PCRE2_16}
  rc:=pcre2_match_w(
{$ELSE}
  rc:=pcre2_match(
{$ENDIF}
    FCode,                   (* the compiled pattern *)
{$IFDEF USE_PCRE2_16}
    PWideChar(FSubject),
{$ELSE}
    TPCRE2_SPTR8(FSubject),
{$ENDIF}
    FSubjectLength,         (* the length of the subject *)
    FStart,                  (* start at offset 0 in the subject *)
    Opts,                    (* default options *)
    FMatchData,              (* block for storing the result *)
    Nil);
{$ENDIF}
  if (rc <= 0) then
    begin
    if (rc=PCRE2_ERROR_NOMATCH) then
      begin
      FreeMatchData;
      Exit(mrNotFound);
      end;
    FreeMatchData;
    FreeCodeData;
    if (rc = 0) then
      raise ERegularExpressionError.CreateFmt(SRegExMatchError,[SErrRegexOvectorTooSmall])
    else
      raise ERegularExpressionError.CreateFmt(SRegExMatchError,[GetPCREErrorMsg(rc)]);
    end;
  Result:=mrFound;
  FResultCount:=rc;
  FResultVector:=pcre2_get_ovector_pointer(FMatchData);
{$IFDEF NEED_UTF_CONVERSION}
  // Convert all UTF-8 byte offsets to UnicodeString code-unit offsets
  for I:=0 to FResultCount*2-1 do
    if FResultVector[I] <> High(SizeUInt) then // High(SizeUInt) = PCRE2_UNSET
      FResultVector[I]:=UTF8OffsetToCharOffset(FUTF8Subject, FResultVector[I]);
{$ENDIF}
  if FResultVector[0]>FStop then
    begin
    FreeMatchData;
    Exit(mrAfterStop);
    end;
  {For i:=0 to FResultCount-1 do
    Writeln(I,': ',FResultVector[2*I],' - ',FResultVector[2*I+1]);}
  if (FResultVector[0]>FResultVector[1]) then
    begin
    Len:=integer(FResultVector[0]-FResultVector[1]);
    S:=Copy(FSubject,FResultVector[1],Len);
    FreeMatchData;
    FreeCodeData;
    raise ERegularExpressionError.CreateFmt(SRegExMatcStartAfterEnd,[S]);
    end;
  // Next should start after current
  FStart:=FResultVector[1];
  GetNamedGroupInfo;
  if Assigned(OnMatch) then
   OnMatch(Self);
end;

function TPerlRegEx.MatchAgain: Boolean;

var
  StartChar,Opts : cuint32;
begin
  Result:=False;
  if FResultVector=nil then
    Exit;
  if Length(FStoredGroups)>0 then
    ClearStoredGroups;
  Opts:=0;
  // Special case, empty TREString.
  if (FResultVector[0]=FResultVector[1]) then
    begin
    if (FResultVector[0]>=FSubjectLength) then
      Exit;
    Opts:=PCRE2_NOTEMPTY_ATSTART or PCRE2_ANCHORED;
    end
  else
    begin
    // Check whether start empty
{$IFDEF NEED_UTF_CONVERSION}
    Startchar:=UTF8OffsetToCharOffset(FUTF8Subject, pcre2_get_startchar(FMatchData));
{$ELSE}
    Startchar:=pcre2_get_startchar(FMatchData);
{$ENDIF}
    if (FStart<=Startchar) then
      begin
      (* Reached end of subject.   *)
      if (startchar>=FSubjectLength) then
        Exit;
      (* Advance by one character. *)
      FStart:=StartChar+1;
      (* If UTF, it may be more than one code unit. *)
      if FIsUtf then
        begin
        While (FStart<FSubjectLength) do
          begin
{$IF defined(NEED_UTF_CONVERSION) or defined(USE_PCRE2_16)}
          // For UTF-16: skip past low surrogates (second half of a surrogate pair)
          if (Ord(FSubject[FStart+1]) < $DC00) or (Ord(FSubject[FStart+1]) > $DFFF) then
            Break;
{$ELSE}
          if ((Ord(Subject[FStart+1]) and $c0)<>$80) then
            Exit;
{$ENDIF}
          Inc(FStart);
          end;
        end;
      end;
    end;
  // If we're behind stop, exit at once.
  Case DoMatch(Opts) of
    mrAfterStop : Exit(False);
    mrNotFound : Result:=False;
    mrFound: Result:=True;
  end;
  (*
    This time, a result of NOMATCH isn't an error. If the value in 'options'
    is zero, it just means we have found all possible matches, so the loop ends.
    Otherwise, it means we have failed to find a non-empty-TREString match at a
    point where there was a previous empty-TREString match. In this case, we do what
    Perl does: advance the matching position by one character, and continue. We
    do this by setting the 'end of previous match' offset, because that is picked
    up at the top of the loop as the point at which to start again.

    There are two complications: (a) When CRLF is a valid newline sequence, and
    the current position is just before it, advance by an extra byte. (b)
    Otherwise we must ensure that we skip an entire UTF character if we are in
    UTF mode.
  *)
  While not Result do
    begin
    if Opts=0 then
      Break;
    // After a failed DoMatch, FResultVector is nil (freed by DoMatch on NOMATCH).
    // Re-create match data so we can use FResultVector for the retry.
    if FResultVector=Nil then
      begin
      if not Compiled then
        Break;
      FMatchData:=pcre2_match_data_create_from_pattern(FCode,Nil);
      if FMatchData=nil then
        raise EOutOfMemory.Create('Cannot allocate regular expression match data');
      FResultVector:=pcre2_get_ovector_pointer(FMatchData);
      end;
    FResultVector[1]:=FStart+1;             (* Advance one code unit *)
    if FCrLFIsNewLine and                   (* If CRLF is a newline & *)
       (FStart<FSubjectLength-2) and        (* we are at CRLF *)
       (FSubject[FStart+1]=#13) and
       (FSubject[Fstart+2]=#10) then
       inc(FResultVector[1])                (* Advance by one more. *)
    else if (FIsUtf) then                     (* Otherwise, ensure we advance a whole UTF character. *)
      begin
      while (FResultVector[1]<FSubjectLength) do
        begin
{$IF defined(NEED_UTF_CONVERSION) or defined(USE_PCRE2_16)}
        // For UTF-16: skip past low surrogates
        if (Ord(FSubject[FResultVector[1]+1]) < $DC00) or (Ord(FSubject[FResultVector[1]+1]) > $DFFF) then
          break;
{$ELSE}
        if ((Ord(subject[FResultVector[1]]) and $c0) <> $80) then
          break;
{$ENDIF}
        inc(FResultVector[1]);
        end;
      end;
    // Advance start position and reset options for the next attempt.
    // This matches the pcre2demo.c algorithm: after failing with
    // PCRE2_NOTEMPTY_ATSTART|PCRE2_ANCHORED, advance past the empty match
    // position and try again with normal (no special) options.
    FStart:=FResultVector[1];
    Opts:=0;
    Case DoMatch(Opts) of
      mrAfterStop :
        begin
        Result:=False;
        Break;
        end;
      mrNotFound : Result:=False;
      mrFound: Result:=True;
    end;
    end;
end;


function TPerlRegEx.ModifiedPrefixLength: SizeInt;
begin
  if not FoundMatch then
    Exit(0);
  { The match still indexes the original subject. Earlier substitutions
    have shifted the start of the match in the modified subject. }
  Result:=FirstOffset+Length(FModifiedSubject)-FSubjectLength;
end;

function TPerlRegEx.Replace: TREString;
begin
  CheckMatch;
  if Assigned(OnReplace) then
    begin
    Result:='';
    OnReplace(Self,Result);
    end
  else
    Result:=ComputeReplacement;
  FModifiedSubject:=Copy(FModifiedSubject,1,ModifiedPrefixLength)+Result+GetSubjectRight;
  ClearStoredGroups;
end;

function TPerlRegEx.ReplaceAll: Boolean;
begin
  Result:=Match;
  if Not Result then
    exit;
  repeat
    Replace;
  until not MatchAgain;
end;

{$IFDEF USEWIDESTRING}
type
  TRegexCaseRange = record
    First, Last, Target, Step: Cardinal;
  end;

{$i regexcase.inc}
{$ENDIF}

function MapCase(Code: Cardinal; Upper: Boolean): Cardinal;
{$IFDEF USEWIDESTRING}
var
  L, H, M: Integer;
{$ENDIF}
begin
  Result:=Code;
  if Code<128 then
    begin
      if Upper and (Code>=Ord('a')) and (Code<=Ord('z')) then
        Dec(Result,32)
      else if not Upper and (Code>=Ord('A')) and (Code<=Ord('Z')) then
        Inc(Result,32);
      Exit;
    end;
{$IFDEF USEWIDESTRING}
  L:=Low(RegexCaseMap[Upper]);
  H:=High(RegexCaseMap[Upper]);
  while L<=H do
    begin
      M:=(L+H) div 2;
      with RegexCaseMap[Upper,M] do
        if Code<First then
          H:=M-1
        else if Code>Last then
          L:=M+1
        else
          begin
            if (Step=1) or not Odd(Code-First) then
              Result:=Target+(Code-First);
            Exit;
          end;
    end;
{$ENDIF}
end;

class function TPerlRegEx.TransForm(aTransform: TTransformation; const S: TREString): TREString;
const
  NonWord = [#0..'&', '(', '*', '+', ',', '-', '.', '?', '<', '[', '{', #$B7];
var
  I: SizeInt;
  Upper: Boolean;
  Code: Cardinal;
begin
  Result:=S;
  I:=1;
  while I<=Length(S) do
    begin
      Code:=Ord(S[I]);
      { First-cap uppercases only ASCII at the start and folds the tail. }
      if (aTransform=tFirstCap) and (I=1) and (Code>=128) then
        begin
          Inc(I);
          Continue;
        end;
      Upper:=(aTransform=tUpperCase) or ((aTransform=tFirstCap) and (I=1)) or
        ((aTransform=tInitialCap) and ((I=1) or CharInSet(S[I-1],NonWord)));
{$IFDEF USEWIDESTRING}
      if (Code>=$D800) and (Code<=$DBFF) and (I<Length(S)) and
         (Ord(S[I+1])>=$DC00) and (Ord(S[I+1])<=$DFFF) then
        begin
          Inc(I);
          Code:=$10000+((Code-$D800) shl 10)+(Ord(S[I])-$DC00);
          { All supplementary pairs in this map share their high surrogate. }
          Code:=$DC00+(MapCase(Code,aTransform=tUpperCase) and $3FF);
        end
      else
{$ENDIF}
        Code:=MapCase(Code,Upper);
      if Code<>Ord(S[I]) then
        Result[I]:={$IFDEF USEWIDESTRING}WideChar{$ELSE}AnsiChar{$ENDIF}(Code);
      Inc(I);
    end;
end;

function InitialCaps(const S: TREString): TREString;
begin
  Result:=TPerlRegEx.TransForm(TPerlRegEx.TTransformation.tInitialCap,S);
end;

function TPerlRegEx.ComputeReplacement: TREString;
var
  I: SizeInt;
begin
  for I:=1 to Length(FReplacement)-1 do
    if (FReplacement[I]='$') or (FReplacement[I]='\') then
      Exit(ExpandReplacement(I));
  Result:=FReplacement;
end;

function TPerlRegEx.ExpandReplacement(I: SizeInt): TREString;
const
  Letters = ['A'..'Z','a'..'z','_'];
  Digits = ['0'..'9'];
var
  S, Value: TREString;
  First, Next, Len: SizeInt;

  { Commit a token only after recognizing the entire reference. An invalid
    marker stays in the literal span and does not hide the next marker. }
  function ReadValue(out Next: SizeInt; out Value: TREString): Boolean;
  var
    P: SizeInt;
    Group, N: Integer;
    Slash: Boolean;
    Mode: TTransformation;
  begin
    Result:=False;
    Slash:=S[I]='\';
    Next:=I+2;
    case S[I+1] of
      '$': Value:='$';
      '\': if Slash then Value:='\' else Exit;
      '_': if Slash then Exit else Value:=FModifiedSubject;
      '&': Value:=MatchedText;
      '+': Value:=Groups[GroupCount];
      #39: Value:=SubjectRight;
      '`': Value:=Copy(FModifiedSubject,1,ModifiedPrefixLength);
      'g':
        begin
          if not Slash or (Next>Len) or (S[Next]<>'<') then Exit;
          Inc(Next);
          P:=Next;
          while (Next<=Len) and CharInSet(S[Next],Letters) do Inc(Next);
          if (Next=P) or (Next>Len) or (S[Next]<>'>') then Exit;
          Value:=NamedGroups[Copy(S,P,Next-P)];
          Inc(Next);
        end;
      '{':
        begin
          if Slash or (Next>Len) then Exit;
          P:=Next;
          if CharInSet(S[P],Digits) then
            begin
              Group:=0;
              repeat
                N:=Ord(S[Next])-Ord('0');
                if Group>(High(Integer)-N) div 10 then Exit;
                Group:=Group*10+N;
                Inc(Next);
              until (Next>Len) or not CharInSet(S[Next],Digits);
            end
          else
            begin
              while (Next<=Len) and CharInSet(S[Next],Letters+Digits) do Inc(Next);
              if Next=P then Exit;
              Group:=-1;
            end;
          if (Next>Len) or (S[Next]<>'}') then Exit;
          if Group=-1 then
            begin
              Group:=NamedGroup(Copy(S,P,Next-P));
              if Group<0 then Exit;
            end;
          Value:=Groups[Group];
          Inc(Next);
        end;
      '0'..'9','u','U','l','L','f','F','i','I':
        begin
          Mode:=tNone;
          if CharInSet(S[I+1],Digits) then
            Dec(Next)
          else
            begin
              if not Slash or (Next>Len) or not CharInSet(S[Next],Digits) then Exit;
              case S[I+1] of
                'u','U': Mode:=tUpperCase;
                'l','L': Mode:=tLowerCase;
                'f','F': Mode:=tFirstCap;
                'i','I': Mode:=tInitialCap;
              end;
            end;
          Group:=Ord(S[Next])-Ord('0');
          Inc(Next);
          { Consume a second digit only if the resulting group exists. }
          if (Next<=Len) and CharInSet(S[Next],Digits) then
            begin
              N:=Group*10+Ord(S[Next])-Ord('0');
              if N<=GroupCount then
                begin
                  Group:=N;
                  Inc(Next);
                end;
            end;
          Value:=Groups[Group];
          if Mode<>tNone then Value:=TransForm(Mode,Value);
        end;
    else
      Exit;
    end;
    Result:=True;
  end;

begin
  S:=FReplacement;
  Len:=Length(S);
  First:=1;
  Result:='';
  repeat
    if ((S[I]='\') or (S[I]='$')) and ReadValue(Next,Value) then
      begin
        if I>First then
          Result:=Result+Copy(S,First,I-First)+Value
        else
          Result:=Result+Value;
        { After a left-context reference Delphi resumes on the last character
          emitted, including the preceding text when the prefix was empty. }
        if (S[I+1]='`') and (Next<=Len) and (Result<>'') and CharInSet(Result[Length(Result)],['$','\']) then
          begin
            Dec(Next);
            S[Next]:=Result[Length(Result)];
            SetLength(Result,Length(Result)-1);
          end;
        I:=Next;
        First:=I;
      end
    else
      Inc(I);
  until I>=Len;
  if First=1 then
    Result:=S
  else if First<=Len then
    Result:=Result+Copy(S,First,Len-First+1);
end;

procedure TPerlRegEx.StoreGroups;

var
  I : Integer;

begin
  CheckMatch;
  SetLength(FStoredGroups,GroupCount+1);
  For I:=0 to GroupCount do
    FStoredGroups[i]:=GetResultString(I);
end;

function TPerlRegEx.NamedGroup(const aName: TREString): Integer;

var
  Ptr : PCRE2_SPTR;
  I : Integer;

begin
  Ptr:=FNameTable;
  for i:=0 to FNameCount-1 do
    begin
{$IFDEF USE_PCRE2_16}
    if (StrLen(Ptr+1)=Length(aName)) and
       CompareMem(Ptr+1,Pointer(aName),Length(aName)*SizeOf(WideChar)) then
      Exit(Ord(Ptr[0]));
{$ELSE}
    if GetStrLen(Ptr+2,FNameEntrySize-3)=aName then
      Exit((Ord(Ptr[0]) shl 8) or Ord(Ptr[1]));
{$ENDIF}
    Inc(Ptr,FNameEntrySize);
    end ;
  Result:=-1;
end;

procedure TPerlRegEx.Split(const aStrings: TStrings; aLimit: Integer);

var
  NewStart,LastEnd,Matches: Integer;

begin
  if Not Assigned(aStrings) then
    raise ERegularExpressionError.Create(SRegExStringsRequired);
  if (aLimit=1) or not Match then
    begin
    aStrings.Add(Subject);
    Exit;
    end;
  LastEnd:=0; // Last match pos
  Matches:=1;
  repeat
    NewStart:=FirstOffset; // Start of current match
    aStrings.Add(Copy(Subject,LastEnd+1,NewStart-LastEnd)); // Copy everything since last match.
    Inc(Matches);
    LastEnd:=NewStart+MatchedLength; // update last match pos.
  until ((aLimit>1) and (Matches>=aLimit)) or not MatchAgain;
  aStrings.Add(TREString(Copy(FSubject,LastEnd+1,FSubjectLength -LastEnd)));
end;

function TPerlRegEx.Split(aLimit: Integer): TREStringDynArray;
var
  L: TStrings;
  I : integer;

begin
  L:=TStringList.Create;
  try
    Split(L,aLimit);
    // We cannot use L.ToStringArray, because the string type may differ :/
    SetLength(Result,L.Count);
    For I:=0 to L.Count-1 do
      Result[I]:=L[I];
  finally
    L.Free;
  end;
end;

procedure TPerlRegEx.SplitCapture(const aStrings: TStrings; aLimit: Integer);

begin
  SplitCapture(aStrings,aLimit,1);
end;

procedure TPerlRegEx.SplitCapture(const aStrings: TStrings; aLimit: Integer; aOffset: Integer);

var
  NewStart,LastEnd,Matches: Integer;

begin
  if Not Assigned(aStrings) then
    raise ERegularExpressionError.Create(SRegExStringsRequired);
  if (aLimit=1) or not Match then
    begin
    aStrings.Add(Subject);
    Exit;
    end;
  Dec(aOffset);
  { Delphi and earlier Moon releases treat Count=2 as unlimited for an interior start. }
  if (aOffset>0) and (aLimit=2) then aLimit:=0;
  LastEnd:=0;
  Matches:=1;
  repeat
    NewStart:=FirstOffset; // Start of current match
    if (NewStart>aOffset) or ((NewStart=aOffset) and (FirstLength<>0)) then
      begin
      aStrings.Add(Copy(Subject,LastEnd+1,NewStart-LastEnd));
      if GroupCount>0 then aStrings.Add(Groups[GroupCount]);
      Inc(Matches);
      LastEnd:=NewStart+MatchedLength;
      end;
  until ((aLimit>1) and (Matches>=aLimit)) or not MatchAgain;
  aStrings.Add(TREString(Copy(FSubject,LastEnd+1,FSubjectLength-LastEnd)));
end;

function TPerlRegEx.SplitCapture(aLimit: Integer; aOffset: Integer): TREStringDynArray;

var
  L: TStrings;
  I : integer;

begin
  L:=TStringList.Create;
  try
    SplitCapture(L,aLimit,aOffset);
    // We cannot use L.ToStringArray, because the string type may differ :/
    SetLength(Result,L.Count);
    For I:=0 to L.Count-1 do
      Result[I]:=L[I];
  finally
    L.Free;
  end;
end;

{ TPerlRegExList }

function TPerlRegExList.GetCount: Integer;
begin
  Result:=FList.Count;
end;

function TPerlRegExList.GetOwnsRegex: Boolean;
begin
  Result:=FList.OwnsObjects;
end;

function TPerlRegExList.GetRegEx(aIndex: Integer): TPerlRegEx;
begin
  Result:=TPerlRegEx(Flist[aIndex])
end;

function TPerlRegExList.GetStart: Integer;
begin
  Result:=FStart;
end;

function TPerlRegExList.GetStop: Integer;
begin
  Result:=FStop;
end;

function TPerlRegExList.GetSubject: TREString;
begin
  Result:=FSubject;
end;

procedure TPerlRegExList.SetRegEx(aIndex: Integer; aValue: TPerlRegEx);
begin
  FList[aIndex]:=aValue;
end;

procedure TPerlRegExList.SetStart(AValue: Integer);
var
  I : Integer;
begin
  if AValue=FStart then exit;
  FStart:=aValue;
  For I:=0 to Count-1 do
    RegEx[I].Start:=aValue;
end;

procedure TPerlRegExList.SetStop(AValue: Integer);
var
  I : Integer;
begin
  if AValue=FStart then exit;
  FStop:=aValue;
  For I:=0 to Count-1 do
    RegEx[I].Stop:=aValue;
end;

procedure TPerlRegExList.SetSubject(aValue: TREString);
var
  I: Integer;
begin
  if aValue=FSUbject then exit;
  FSubject:=aValue;
  for I:=Count-1 downto 0 do
    RegEx[I].Subject:=Subject;
  FMatch:=nil;
end;

procedure TPerlRegExList.UpdateRegEx(const aRegEx: TPerlRegEx);
begin
  aRegEx.Subject:=FSubject;
  ARegEx.Start:=FStart;
  ARegEx.Stop:=FStop;
end;

constructor TPerlRegExList.Create(OwnsRegex: Boolean);
begin
  FList:=TFPObjectList.Create(OwnsRegex);
end;

destructor TPerlRegExList.Destroy;
begin
  FreeAndNil(FList);
  inherited Destroy;
end;

function TPerlRegExList.Add(const aRegEx: TPerlRegEx): Integer;
begin
  Result:=FList.Add(aRegEx);
  UpdateRegEx(aRegEx);
end;

procedure TPerlRegExList.Clear;
begin
  FList.Clear;
end;

procedure TPerlRegExList.Delete(aIndex: Integer);
begin
  FList.Delete(aIndex);
end;

function TPerlRegExList.IndexOf(const aRegEx: TPerlRegEx): Integer;
begin
  Result:=FList.IndexOf(aRegex);
end;

procedure TPerlRegExList.Insert(aIndex: Integer; const aRegEx: TPerlRegEx);
begin
  FList.Insert(aIndex,aRegex);
end;

function TPerlRegExList.Match: Boolean;
begin
  SetStart(1);
  FMatch:=nil;
  Result:=MatchAgain;
end;

function TPerlRegExList.MatchAgain: Boolean;

var
  PRE : TPerlRegEx;
  I,StartAt,Current: Integer;

begin
  // Determine start position
  if not Assigned(FMatch) then
    StartAt:=Start
  else
    With FMatch do
      StartAt:=0;  // MVC todo {InternalGetMatchedOffset+InternalGetMatchedLength};
  FMatch:=nil;
  Current:=-1;
  // Check all regexes for new closest match.
  I:=0;
  While (I<Count) and (Current>StartAt) do
    begin
    PRE:=RegEx[I];
    // Should we search this regex again ?
    if (not PRE.FoundMatch) or (PRE.FirstOffset<StartAt) then
      begin
      PRE.Start:=StartAt;
      PRE.MatchAgain;
      end;
    // New first position found ?
    if PRE.FoundMatch and ((FMatch=Nil) or (PRE.FirstOffset<Current)) then
      begin
      Current:=Pre.FirstOffset;
      FMatch:=PRE;
      end;
    Inc(I);
    end;
  Result:=Current<>-1;
end;

end.
