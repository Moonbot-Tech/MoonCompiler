{%MainUnit sysutils.pp}

{
    *********************************************************************
    Copyright (C) 1997, 1998 Gertjan Schouten

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************

    System Utilities For Free Pascal
}

{   NewStr creates a new PString and assigns S to it
    if length(s) = 0 NewStr returns Nil   }

function NewStr(const S: string): PString;
begin
  if (S='') then
   Result:=nil
  else
   begin
     new(result);
     if (Result<>nil) then
       Result^:=s;
   end;
end;

{$ifdef dummy}
{ declaring this breaks delphi compatibility and e.g. tw3721.pp }
FUNCTION NewStr (Const S: ShortString): PShortString;
VAR P: PShortString;
BEGIN
   If (S = '') Then
     P := Nil
    Else
     Begin               { Return nil }
     GetMem(P, Length(S) + 1);                        { Allocate memory }
     If (P<>Nil) Then P^ := S;                        { Hold string }
     End;
   NewStr := P;                                       { Return result }
END;
{$endif dummy}

{   DisposeStr frees the memory occupied by S   }

procedure DisposeStr(S: PString);
begin
  if S <> Nil then
   begin
     dispose(s);
     S:=nil;
   end;
end;

PROCEDURE DisposeStr (S: PShortString);
BEGIN
   If (S <> Nil) Then FreeMem(S, Length(S^) + 1);     { Release memory }
END;


{   AssignStr assigns S to P^   }

procedure AssignStr(var P: PString; const S: string);
begin
  P^ := s;
end ;

{   AppendStr appends S to Dest   }

procedure AppendStr(var Dest: String; const S: string);
begin
Dest := Dest + S;
end ;

function IsLeadChar(C: AnsiChar): Boolean; inline;

begin
  Result:=C in LeadBytes;
end;

function IsLeadChar(B: Byte): Boolean; inline;


begin
  Result:=AnsiChar(B) in LeadBytes;
end;

Function InternalChangeCase(Const S : AnsiString; const Chars: TSysCharSet; const Adjustment: Longint): AnsiString;
  var
    i : Integer;
    P : PAnsiChar;
    Unique : Boolean;
  begin
    Result := S;
    if Result='' then
      exit;
    Unique:=false;
    P:=PAnsiChar(Result);
    for i:=1 to Length(Result) do
      begin
        if CharInSet(P^,Chars) then
          begin
            if not Unique then
              begin
                UniqueString(Result);
                p:=@Result[i];
                Unique:=true;
              end;
            P^:=AnsiChar(Ord(P^)+Adjustment);
          end;
        Inc(P);
      end;
  end;


{   UpperCase returns a copy of S where all lowercase characters ( from a to z )
    have been converted to uppercase   }
Function UpperCase(Const S : AnsiString) : AnsiString;
  begin
    Result:=InternalChangeCase(S,['a'..'z'],-32);
  end;


function UpperCase(const s: ansistring; LocaleOptions: TLocaleOptions): ansistring; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    case LocaleOptions of
      loInvariantLocale: Result:=UpperCase(s);
      loUserLocale: Result:=AnsiUpperCase(s);
    end;
  end;

{   LowerCase returns a copy of S where all uppercase characters ( from A to Z )
    have been converted to lowercase  }
Function Lowercase(Const S : AnsiString) : AnsiString;
  begin
    Result:=InternalChangeCase(S,['A'..'Z'],32);
  end;


function LowerCase(const s: ansistring; LocaleOptions: TLocaleOptions): ansistring; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    case LocaleOptions of
      loInvariantLocale: Result:=LowerCase(s);
      loUserLocale: Result:=AnsiLowerCase(s);
    end;
  end;


function LowerCase(const V: variant): string; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
  {$IFDEF UNICODERTL}
    result:=LowerCase(widestring(V));
  {ELSE}
    result:=LowerCase(ansistring(V));
  {$ENDIF}
  end;


{   CompareStr compares S1 and S2, the result is the based on
    subtraction of the ascii values of the characters in S1 and S2
    case     result
    S1 < S2  < 0
    S1 > S2  > 0
    S1 = S2  = 0     }

{$IF SIZEOF(SIZEINT)>SIZEOF(INTEGER)}
Function DoCapSizeInt(SI : SizeInt) : Integer; inline;

begin
  if (SI<0) then
    result:=-1
  else if (SI>0) then
    result:=1
  else
    result:=0;
end;
{$DEFINE CAPSIZEINT:=DoCapSizeInt}
{$ELSE}
{$DEFINE CAPSIZEINT:=}
{$ENDIF}

function CompareStr(const S1, S2: string): Integer;
{$ifdef UNICODERTL}
begin
  Result:=CAPSIZEINT(UnicodeCompareStr(S1,S2));
end;
{$else UNICODERTL}
var count, count1, count2: SizeInt;
begin
  Count1 := Length(S1);
  Count2 := Length(S2);
  if Count1>Count2 then
    Count:=Count2
  else
    Count:=Count1;
  result := CompareMemRange(Pointer(S1),Pointer(S2), Count);
  if result=0 then
    // CAPSIZEINT is no-op if Sizeof(Sizeint)<=SizeOF(Integer)
    result:=CAPSIZEINT(Count1-Count2);
end;
{$endif UNICODERTL}

function CompareStr(const S1, S2: string; LocaleOptions: TLocaleOptions): Integer; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
begin
  case LocaleOptions of
    loInvariantLocale: Result:=CompareStr(S1,S2);
    loUserLocale: Result:=AnsiCompareStr(S1,S2);
  end;
end;

{   CompareMemRange returns the result of comparison of Length bytes at P1 and P2
    case       result
    P1 < P2    < 0
    P1 > P2    > 0
    P1 = P2    = 0    }

function CompareMemRange(P1, P2: Pointer; Length: PtrUInt): integer;{$ifdef SYSUTILSINLINE}inline;{$endif}
begin
  If P1=P2 then
    Result:=0
  else
    Result:=CompareByte(P1^,P2^,Length);
end;

function CompareMem(P1, P2: Pointer; Length: PtrUInt): Boolean;{$ifdef SYSUTILSINLINE}inline;{$endif}
begin
  if P1=P2 then
    Result:=True
  else
    Result:=CompareByte(P1^,P2^,Length)=0;
end;


{   CompareText compares S1 and S2, the result is the based on
    subtraction of the ascii values of characters in S1 and S2
    comparison is case-insensitive
    case     result
    S1 < S2  < 0
    S1 > S2  > 0
    S1 = S2  = 0     }

{$if defined(UNICODERTL) and defined(CPUX86_64)}
{$push}{$asmmode intel}
function CompareText(const S1, S2: string): Integer; overload; assembler; nostackframe;
asm
  {$ifndef FPC_ABI_WIN64}
  mov rcx,rdi
  mov rdx,rsi
  {$endif}
  cmp rcx,rdx
  je @@TextSame
  xor r8d,r8d
  xor r9d,r9d
  test rcx,rcx
  jz @@TextLengthB
  mov r8,[rcx-8]
@@TextLengthB:
  test rdx,rdx
  jz @@TextMin
  mov r9,[rdx-8]
@@TextMin:
  xor r11d,r11d
  cmp r8,r9
  je @@TextCount
  jb @@TextLess
  mov r8,r9
  mov r11d,1
  jmp @@TextCount
@@TextLess:
  mov r11d,-1
@@TextCount:
  test r8,r8
  jz @@TextLengthResult
  cmp r8,8
  jb @@TextPairCount
  movdqu xmm4,[rip+@@TextLower]
  movdqu xmm5,[rip+@@TextUpper]
@@TextVector:
  movdqu xmm0,[rcx]
  movdqu xmm1,[rdx]
  movdqa xmm2,xmm0
  pcmpeqw xmm2,xmm1
  pmovmskb eax,xmm2
  cmp eax,65535
  je @@TextAdvanceVector
  { Signed word comparisons leave every non-ASCII UTF16 code unit unchanged. }
  movdqa xmm2,xmm0
  pcmpgtw xmm2,xmm4
  movdqa xmm3,xmm5
  pcmpgtw xmm3,xmm0
  pand xmm2,xmm3
  psrlw xmm2,15
  psllw xmm2,5
  pxor xmm0,xmm2
  movdqa xmm2,xmm1
  pcmpgtw xmm2,xmm4
  movdqa xmm3,xmm5
  pcmpgtw xmm3,xmm1
  pand xmm2,xmm3
  psrlw xmm2,15
  psllw xmm2,5
  pxor xmm1,xmm2
  pcmpeqw xmm0,xmm1
  pmovmskb eax,xmm0
  cmp eax,65535
  je @@TextAdvanceVector
  not eax
  and eax,65535
  bsf eax,eax
  shr eax,1
  movzx r10d,word ptr [rcx+rax*2]
  movzx r9d,word ptr [rdx+rax*2]
  mov eax,r10d
  jmp @@TextDifference
@@TextAdvanceVector:
  add rcx,16
  add rdx,16
  sub r8,8
  cmp r8,8
  jae @@TextVector
  test r8,r8
  jz @@TextLengthResult
@@TextPairCount:
  cmp r8,2
  jb @@TextScalar
@@TextPair:
  mov eax,dword ptr [rcx]
  mov r9d,dword ptr [rdx]
  cmp eax,r9d
  jne @@TextPairDifference
  add rcx,4
  add rdx,4
  sub r8,2
  cmp r8,2
  jae @@TextPair
  test r8,r8
  jz @@TextLengthResult
@@TextScalar:
  movzx eax,word ptr [rcx]
  movzx r9d,word ptr [rdx]
  cmp eax,r9d
  je @@TextAdvanceScalar
@@TextDifference:
  lea r10d,[eax-97]
  cmp r10d,25
  ja @@TextFirstReady
  sub eax,32
@@TextFirstReady:
  lea r10d,[r9d-97]
  cmp r10d,25
  ja @@TextSecondReady
  sub r9d,32
@@TextSecondReady:
  sub eax,r9d
  jnz @@TextReturn
@@TextAdvanceScalar:
  add rcx,2
  add rdx,2
  dec r8
  jnz @@TextScalar
@@TextLengthResult:
  mov eax,r11d
@@TextReturn:
  ret
@@TextSame:
  xor eax,eax
  ret
@@TextPairDifference:
  movzx eax,ax
  movzx r9d,r9w
  cmp eax,r9d
  je @@TextAdvanceScalar
  jmp @@TextDifference
  align 32
@@TextLower:
  dq $0060006000600060,$0060006000600060
@@TextUpper:
  dq $007B007B007B007B,$007B007B007B007B
end;
{$pop}

{$else}
function CompareText(const S1, S2: string): Integer; overload;

var
  i, count, count1, count2: sizeint;
  {$ifdef UNICODERTL}
  Chr1, Chr2: Word;
  {$ifdef CPUX86_64}
  Pair1, Pair2: Cardinal;
  {$endif CPUX86_64}
  {$else UNICODERTL}
  Chr1, Chr2: Byte;
  {$endif UNICODERTL}
  P1, P2: PChar;
begin
  if Pointer(S1)=Pointer(S2) then
    Exit(0);
  Count1:=Length(S1);
  Count2:=Length(S2);
  if Count1>Count2 then
    Count:=Count2
  else
    Count:=Count1;
  P1:=PChar(S1);
  P2:=PChar(S2);
  i:=0;
  {$if defined(UNICODERTL) and defined(CPUX86_64)}
  while i+1<Count do
    begin
      Pair1:=PCardinal(@P1[i])^;
      Pair2:=PCardinal(@P2[i])^;
      if Pair1<>Pair2 then
        begin
          Chr1:=Word(Pair1);
          Chr2:=Word(Pair2);
          if Chr1<>Chr2 then
            begin
              if (Chr1>=Ord('a')) and (Chr1<=Ord('z')) then
                Dec(Chr1,32);
              if (Chr2>=Ord('a')) and (Chr2<=Ord('z')) then
                Dec(Chr2,32);
              if Chr1<>Chr2 then
                Exit(Chr1-Chr2);
            end;
          Chr1:=Pair1 shr 16;
          Chr2:=Pair2 shr 16;
          if Chr1<>Chr2 then
            begin
              if (Chr1>=Ord('a')) and (Chr1<=Ord('z')) then
                Dec(Chr1,32);
              if (Chr2>=Ord('a')) and (Chr2<=Ord('z')) then
                Dec(Chr2,32);
              if Chr1<>Chr2 then
                Exit(Chr1-Chr2);
            end;
        end;
      Inc(i,2);
    end;
  {$endif UNICODERTL and CPUX86_64}
  while i<Count do
    begin
      {$ifdef UNICODERTL}
      Chr1:=Word(P1[i]);
      Chr2:=Word(P2[i]);
      {$else UNICODERTL}
      Chr1:=Byte(P1[i]);
      Chr2:=Byte(P2[i]);
      {$endif UNICODERTL}
      if Chr1<>Chr2 then
        begin
          if (Chr1>=Ord('a')) and (Chr1<=Ord('z')) then
            Dec(Chr1,32);
          if (Chr2>=Ord('a')) and (Chr2<=Ord('z')) then
            Dec(Chr2,32);
          if Chr1<>Chr2 then
            Exit(Chr1-Chr2);
        end;
      Inc(i);
    end;
  // CAPSIZEINT is no-op if Sizeof(Sizeint)<=SizeOF(Integer)
  Result:=CAPSIZEINT(Count1-Count2);
end;

{$endif}

function CompareText(const S1, S2: string; LocaleOptions: TLocaleOptions): Integer; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}

begin
  case LocaleOptions of
    loInvariantLocale: Result:=CompareText(S1,S2);
    loUserLocale: Result:=AnsiCompareText(S1,S2);
  end;
end;

{$if defined(UNICODERTL) and defined(CPUX86_64)}
{$push}{$asmmode intel}
{ The inline caller checks equal lengths and identity. This equality-only
  leaf receives the count once and needs no string headers or ordering. }
function SameTextContents(A, B: Pointer; Count: SizeInt): Boolean; assembler; nostackframe;
asm
  {$ifndef FPC_ABI_WIN64}
  mov r8,rdx
  mov rcx,rdi
  mov rdx,rsi
  {$endif}
  test r8,r8
  jz @@SameTrue
  cmp r8,8
  jb @@SamePairCount
  { Ordinary early mismatches need only the first UTF16 code unit. }
  movzx eax,word ptr [rcx]
  movzx r9d,word ptr [rdx]
  xor r9d,eax
  jz @@SameVectorPrepare
  cmp r9d,32
  jne @@SameFalse
  or eax,32
  sub eax,97
  cmp eax,25
  ja @@SameFalse
@@SameVectorPrepare:
  movdqu xmm4,[rip+@@SameLower]
  movdqu xmm5,[rip+@@SameUpper]
@@SameVector:
  movdqu xmm0,[rcx]
  movdqu xmm1,[rdx]
  movdqa xmm2,xmm0
  pcmpeqw xmm2,xmm1
  pmovmskb eax,xmm2
  cmp eax,65535
  je @@SameAdvanceVector
  movdqa xmm2,xmm0
  pcmpgtw xmm2,xmm4
  movdqa xmm3,xmm5
  pcmpgtw xmm3,xmm0
  pand xmm2,xmm3
  psrlw xmm2,15
  psllw xmm2,5
  pxor xmm0,xmm2
  movdqa xmm2,xmm1
  pcmpgtw xmm2,xmm4
  movdqa xmm3,xmm5
  pcmpgtw xmm3,xmm1
  pand xmm2,xmm3
  psrlw xmm2,15
  psllw xmm2,5
  pxor xmm1,xmm2
  pcmpeqw xmm0,xmm1
  pmovmskb eax,xmm0
  cmp eax,65535
  jne @@SameFalse
@@SameAdvanceVector:
  add rcx,16
  add rdx,16
  sub r8,8
  cmp r8,8
  jae @@SameVector
  test r8,r8
  jz @@SameTrue
@@SamePairCount:
  cmp r8,2
  jb @@SameTail
@@SamePair:
  mov eax,dword ptr [rcx]
  mov r9d,dword ptr [rdx]
  cmp eax,r9d
  je @@SameAdvancePair
  xor r9d,eax
  test r9w,r9w
  jz @@SameHigh
  cmp r9w,32
  jne @@SameFalse
  movzx r10d,ax
  or r10d,32
  sub r10d,97
  cmp r10d,25
  ja @@SameFalse
@@SameHigh:
  shr r9d,16
  jz @@SameAdvancePair
  cmp r9d,32
  jne @@SameFalse
  shr eax,16
  or eax,32
  sub eax,97
  cmp eax,25
  ja @@SameFalse
@@SameAdvancePair:
  add rcx,4
  add rdx,4
  sub r8,2
  cmp r8,2
  jae @@SamePair
  test r8,r8
  jz @@SameTrue
@@SameTail:
  movzx eax,word ptr [rcx]
  movzx r9d,word ptr [rdx]
  xor r9d,eax
  jz @@SameTrue
  cmp r9d,32
  jne @@SameFalse
  or eax,32
  sub eax,97
  cmp eax,25
  ja @@SameFalse
@@SameTrue:
  mov eax,1
  ret
@@SameFalse:
  xor eax,eax
  ret
  align 32
@@SameLower:
  dq $0060006000600060,$0060006000600060
@@SameUpper:
  dq $007B007B007B007B,$007B007B007B007B
end;
{$pop}
{$endif}

function SameText(const s1,s2:String):Boolean; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}
{$if defined(UNICODERTL) and defined(CPUX86_64)}
var Count: SizeInt;
{$endif}
begin
{$if defined(UNICODERTL) and defined(CPUX86_64)}
  Count:=Length(s1);
  Result:=(Count=Length(s2)) and ((Pointer(s1)=Pointer(s2)) or
    SameTextContents(Pointer(s1),Pointer(s2),Count));
{$else}
  Result:=(Length(s1)=Length(s2)) and ((Pointer(s1)=Pointer(s2)) or (CompareText(s1,s2)=0));
{$endif}
end;

function SameText(const s1,s2:String; LocaleOptions: TLocaleOptions):Boolean; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}

begin
  case LocaleOptions of
    loInvariantLocale: Result:=SameText(S1,S2);
    loUserLocale: Result:=AnsiSameText(S1,S2);
  end;
end;

function SameStr(const s1,s2:String):Boolean; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}

begin
 Result:=(Length(s1)=Length(s2)) and (CompareStr(S1,S2)=0);
end;

function SameStr(const s1,s2:String; LocaleOptions: TLocaleOptions):Boolean; overload;{$ifdef SYSUTILSINLINE}inline;{$endif}

begin
  case LocaleOptions of
    loInvariantLocale: Result:=SameStr(S1,S2);
    loUserLocale: Result:=AnsiSameStr(S1,S2);
  end;
end;

{$ifndef FPC_NOGENERICANSIROUTINES}
{==============================================================================}
{   Ansi string functions                                                      }
{   these functions rely on the character set loaded by the OS                 }
{==============================================================================}

type
  TCaseTranslationTable = array[0..255] of AnsiChar;

var
  { Tables with upper and lowercase forms of character sets.
    MUST be initialized with the correct code-pages }
  UpperCaseTable: TCaseTranslationTable;
  LowerCaseTable: TCaseTranslationTable;

function GenericAnsiUpperCase(const s: ansistring): ansistring;
  var
    len, i: integer;
begin
  len := length(s);
  SetLength(result, len);
  for i := 1 to len do
     result[i] := UpperCaseTable[ord(s[i])];
end;


function GenericAnsiLowerCase(const s: ansistring): ansistring;
  var
    len, i: integer;
begin
  len := length(s);
  SetLength(result, len);
  for i := 1 to len do
     result[i] := LowerCaseTable[ord(s[i])];
end;


function GenericAnsiCompareStr(const S1, S2: ansistring): PtrInt;
  Var
    I,L1,L2 : SizeInt;
begin
  Result:=0;
  L1:=Length(S1);
  L2:=Length(S2);
  I:=1;
  While (Result=0) and ((I<=L1) and (I<=L2)) do
    begin
    Result:=Ord(S1[I])-Ord(S2[I]); //!! Must be replaced by ansi characters !!
    Inc(I);
    end;
  If Result=0 Then
    Result:=L1-L2;
end;

function GenericAnsiCompareText(const S1, S2: ansistring): PtrInt;
  Var
    I,L1,L2 : SizeInt;
begin
  Result:=0;
  L1:=Length(S1);
  L2:=Length(S2);
  I:=1;
  While (Result=0) and ((I<=L1) and (I<=L2)) do
    begin
    Result:=Ord(LowerCaseTable[Ord(S1[I])])-Ord(LowerCaseTable[Ord(S2[I])]); //!! Must be replaced by ansi characters !!
    Inc(I);
    end;
  If Result=0 Then
    Result:=L1-L2;
end;

function GenericAnsiStrComp(S1, S2: PAnsiChar): PtrInt;

begin
  Result:=0;
  If S1=Nil then
    begin
      If S2=Nil Then Exit;
      result:=-1;
      exit;
    end;
  If S2=Nil then
    begin
      Result:=1;
      exit;
    end;
  While (Result=0) and (S1^<>#0) and (S2^<>#0) do begin
    Result:=Ord(S1^)-Ord(S2^); //!! Must be replaced by ansi characters !!
    Inc(S1);
    Inc(S2);
  end;
  if (Result=0) and (S1^<>S2^) then // loop ended because exactly one has #0
    if S1^=#0 then // shorter string is smaller
      result:=-1
    else
      result:=1;
end;


function GenericAnsiStrIComp(S1, S2: PAnsiChar): PtrInt;

begin
  Result:=0;
  If S1=Nil then
    begin
    If S2=Nil Then Exit;
    result:=-1;
    exit;
    end;
  If S2=Nil then
    begin
    Result:=1;
    exit;
    end;
  While (Result=0) and (S1^<>#0) and (S2^<>#0) do begin
    Result:=Ord(LowerCaseTable[Ord(S1[0])])-Ord(LowerCaseTable[Ord(S2[0])]); //!! Must be replaced by ansi characters !!
    Inc(S1);
    Inc(S2);
  end;
  if (Result=0) and (s1[0]<>s2[0]) then //length(s1)<>length(s2)
    if s1[0]=#0 then
      Result:=-1 //s1 shorter than s2
    else
      Result:=1; //s1 longer than s2
end;


function GenericAnsiStrLComp(S1, S2: PAnsiChar; MaxLen: PtrUInt): PtrInt;

Var I : PtrUInt;

begin
  Result:=0;
  If MaxLen=0 then exit;
  If S1=Nil then
    begin
    If S2=Nil Then Exit;
    result:=-1;
    exit;
    end;
  If S2=Nil then
    begin
    Result:=1;
    exit;
    end;
  I:=0;
  Repeat
    Result:=Ord(S1[0])-Ord(S2[0]); //!! Must be replaced by ansi characters !!
    Inc(S1);
    Inc(S2);
    Inc(I);
  Until (Result<>0) or (I=MaxLen)
end;


function GenericAnsiStrLIComp(S1, S2: PAnsiChar; MaxLen: PtrUInt): PtrInt;

Var I : PtrUInt;

begin
  Result:=0;
  If MaxLen=0 then exit;
  If S1=Nil then
    begin
    If S2=Nil Then Exit;
    result:=-1;
    exit;
    end;
  If S2=Nil then
    begin
    Result:=1;
    exit;
    end;
  I:=0;
  Repeat
    Result:=Ord(LowerCaseTable[Ord(S1[0])])-Ord(LowerCaseTable[Ord(S2[0])]); //!! Must be replaced by ansi characters !!
    Inc(S1);
    Inc(S2);
    Inc(I);
  Until (Result<>0) or (I=MaxLen)
end;


function GenericAnsiStrLower(Str: PAnsiChar): PAnsiChar;
begin
result := Str;
if Str <> Nil then begin
   while Str^ <> #0 do begin
      Str^ := LowerCaseTable[byte(Str^)];
      Str := Str + 1;
      end;
   end;
end;


function GenericAnsiStrUpper(Str: PAnsiChar): PAnsiChar;
begin
result := Str;
if Str <> Nil then begin
   while Str^ <> #0 do begin
      Str^ := UpperCaseTable[byte(Str^)];
      Str := Str + 1;
      end ;
   end ;
end ;
{$endif FPC_NOGENERICANSIROUTINES}

function AnsiSameText(const s1,s2:String):Boolean;{$ifdef SYSUTILSINLINE}inline;{$endif}

begin
{$ifdef UNICODERTL}
 { the plain-ASCII fast path of UnicodeSameText; the locale for the rest }
 AnsiSameText:=UnicodeSameText(S1,S2);
{$else}
 AnsiSameText:=AnsiCompareText(S1,S2)=0;
{$endif}
end;

function AnsiSameStr(const s1,s2:String):Boolean;{$ifdef SYSUTILSINLINE}inline;{$endif}

begin
  AnsiSameStr:=AnsiCompareStr(S1,S2)=0;
end;

function AnsiLastChar(const S: AnsiString): PAnsiChar;

begin
  //!! No multibyte yet, so we return the last one.
  result:=StrEnd(PAnsiChar(pointer(S)));  // strend checks for nil
  Dec(Result);
end ;

function AnsiLastChar(const S: UnicodeString): PWideChar;

begin
  //!! No multibyte yet, so we return the last one.
  result:=StrEnd(PWideChar(Pointer(S)));  // strend checks for nil
  Dec(Result);
end ;

function AnsiStrLastChar(Str: PAnsiChar): PAnsiChar;
begin
  //!! No multibyte yet, so we return the last one.
  result:=StrEnd(Str);
  Dec(Result);
end ;


function AnsiUpperCase(const s: string): string;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
{$ifdef UNICODERTL}
    result:=widestringmanager.UpperUnicodeStringProc(s);
{$else}
    result:=widestringmanager.UpperAnsiStringProc(s);
{$endif}
  end;


function AnsiLowerCase(const s: string): string;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
{$ifdef UNICODERTL}
    result:=widestringmanager.LowerUnicodeStringProc(s);
{$else}
    result:=widestringmanager.LowerAnsiStringProc(s);
{$endif}
  end;


function AnsiCompareStr(const S1, S2: string): integer;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    // CAPSIZEINT is no-op if Sizeof(Sizeint)<=SizeOF(Integer)
{$ifdef UNICODERTL}
    result:=CAPSIZEINT(widestringmanager.CompareUnicodeStringProc(s1,s2,[]));
{$else}
    result:=CAPSIZEINT(widestringmanager.CompareStrAnsiStringProc(s1,s2));
{$endif}
  end;


function AnsiCompareText(const S1, S2: string): integer;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    // CAPSIZEINT is no-op if Sizeof(Sizeint)<=SizeOF(Integer)
{$ifdef UNICODERTL}
    result:=CAPSIZEINT(widestringmanager.CompareUnicodeStringProc(s1,s2,[coIgnoreCase]));
{$else}
    result:=CAPSIZEINT(widestringmanager.CompareTextAnsiStringProc(s1,s2));
{$endif}
  end;


function AnsiStrComp(S1, S2: PAnsiChar): integer;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    // CAPSIZEINT is no-op if Sizeof(Sizeint)<=SizeOF(Integer)
    result:=CAPSIZEINT(widestringmanager.StrCompAnsiStringProc(s1,s2));
  end;


function AnsiStrIComp(S1, S2: PAnsiChar): integer;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    // CAPSIZEINT is no-op if Sizeof(Sizeint)<=SizeOF(Integer)
    result:=CAPSIZEINT(widestringmanager.StrICompAnsiStringProc(s1,s2));
  end;


function AnsiStrLComp(S1, S2: PAnsiChar; MaxLen: SizeUInt): Integer;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    // CAPSIZEINT is no-op if Sizeof(Sizeint)<=SizeOF(Integer)
    result:=CAPSIZEINT(widestringmanager.StrLCompAnsiStringProc(s1,s2,maxlen));
  end;


function AnsiStrLIComp(S1, S2: PAnsiChar; MaxLen: SizeUint): Integer;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    // CAPSIZEINT is no-op if Sizeof(Sizeint)<=SizeOF(Integer)
    result:=CAPSIZEINT(widestringmanager.StrLICompAnsiStringProc(s1,s2,maxlen));
  end;


function AnsiStrLower(Str: PAnsiChar): PAnsiChar;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    result:=widestringmanager.StrLowerAnsiStringProc(Str);
  end;


function AnsiStrUpper(Str: PAnsiChar): PAnsiChar;{$ifdef SYSUTILSINLINE}inline;{$endif}
  begin
    result:=widestringmanager.StrUpperAnsiStringProc(Str);
  end;


{==============================================================================}
{  End of Ansi functions                                                       }
{==============================================================================}

{   Trim returns a copy of S with blanks characters on the left and right stripped off   }

function Trim(const S: ansistring; mode: TTrimMode): ansistring;
var
  start, ed, ns: SizeInt;
begin
  start := 1;
  ns := Length(S);
  ed := ns;
  if mode <> TTrimMode.Right then
    while (start <= ed) and (S[start] <= ' ') do
      inc(start);
  if mode <> TTrimMode.Left then
    while (start <= ed) and (S[ed] <= ' ') do
      dec(ed);
  if (start = 1) and (ed = ns) then
    Result := S
  else
    Result := Copy(S, start, ed - start + 1);
end;

function Trim(const S: ansistring): ansistring;
begin
  result := Trim(S, TTrimMode.Both);
end ;

{   TrimLeft returns a copy of S with all blank characters on the left stripped off  }

function TrimLeft(const S: ansistring): ansistring;
begin
  result := Trim(S, TTrimMode.Left);
end ;

{   TrimRight returns a copy of S with all blank characters on the right stripped off  }

function TrimRight(const S: ansistring): ansistring;
begin
  result := Trim(S, TTrimMode.Right);
end ;

{   QuotedStr returns S quoted left and right and every single quote in S
    replaced by two quotes   }

function QuotedStr(const S: string): string;
begin
result := AnsiQuotedStr(s, '''');
end ;

{   AnsiQuotedStr returns S quoted left and right by Quote,
    and every single occurance of Quote replaced by two   }

function AnsiQuotedStr(const S: string; Quote: Char): string;
var i, j, count: integer;
begin
result := '' + Quote;
count := length(s);
i := 0;
j := 0;
while i < count do begin
   i := i + 1;
   if S[i] = Quote then begin
      result := result + copy(S, 1 + j, i - j) + Quote;
      j := i;
      end ;
   end ;
if i <> j then
   result := result + copy(S, 1 + j, i - j);
result := result + Quote;
end ;

{   AnsiExtractQuotedStr returns a copy of Src with quote characters
    deleted to the left and right and double occurances
    of Quote replaced by a single Quote   }

function AnsiExtractQuotedStr(var Src: PWideChar; Quote: WideChar): Widestring;

var
  P,Q,R: PWideChar;
begin
 result:='';
 if Src=Nil then exit;
 P := Src;
 Q := StrEnd(P);
 if P=Q then
   exit;
 if P^<>quote then
   exit(strpas(P));
 inc(p);
 setlength(result,(Q-P)+1);
 R:=@Result[1];
 while P <> Q do
   begin
     R^:=P^;
     inc(R);
     if (P^ = Quote) then
       begin
         P := P + 1;
         if (p^ <> Quote) then
          begin
            dec(R);
            break;
          end;
       end;
     P := P + 1;
   end ;
 src:=p;
 SetLength(result, (R-PWideChar(@Result[1])));
end ;

function AnsiExtractQuotedStr(var  Src: PAnsiChar; Quote: AnsiChar): Ansistring;
var
  P,Q,R: PAnsiChar;
begin
 result:='';
 if Src=Nil then exit;
 P := Src;
 Q := StrEnd(P);
 if P=Q then
   exit;
 if P^<>quote then
   exit(strpas(P));
 inc(p);
 setlength(result,(Q-P)+1);
 R:=@Result[1];
 while P <> Q do
   begin
     R^:=P^;
     inc(R);
     if (P^ = Quote) then
       begin
         P := P + 1;
         if (p^ <> Quote) then
          begin
            dec(R);
            break;
          end;
       end;
     P := P + 1;
   end ;
 src:=p;
 SetLength(result, (R-PAnsiChar(@Result[1])));
end ;

function AnsiExtractQuotedStr(var Src: PWideChar; Quote: AnsiChar): Widestring;
begin
  Result:=AnsiExtractQuotedStr(Src,WideChar(Quote));
end;

{  Change CRLF, CR or LF with the default for the current platform  }

function AdjustLineBreaks(const S: string): string;

begin
  Result:=AdjustLineBreaks(S,DefaultTextLineBreakStyle);
end;

{  Change CRLF, CR or LF with the indicated style }

function AdjustLineBreaks(const S: string; Style: TTextLineBreakStyle): string;
var
  Sp,Se,SLiteralStart,SLiteralEnd,Rp: PChar;
begin
  Result:='';
  repeat { Does two iterations, first is prepass, second fills the result with data and is distinguished by Assigned(Pointer(Result)). }
    Rp:=Pointer(Result);
    Sp:=PChar(S); { Readable #0 for empty string. }
    Se:=Sp+Length(S);
    SLiteralStart:=Sp;
    repeat
      while (Sp<Se) and not (Sp^ in [#13,#10]) do
        Inc(Sp);
      SLiteralEnd:=Sp; { Save position before consuming line ending. }
      if Sp^=#10 then { These accesses rely on terminating #0. }
        begin
          Inc(Sp);
          if Style=tlbsLF then
            continue;
        end
      else if Sp^=#13 then
        if Sp[1]=#10 then
          begin
            Inc(Sp,2);
            if Style=tlbsCRLF then
              continue;
          end
        else
          begin
            Inc(Sp);
            if Style=tlbsCR then
              continue;
          end;
      if Assigned(Pointer(Result)) then
        Move(SLiteralStart^,Rp^,Pointer(SLiteralEnd)-Pointer(SLiteralStart)); { Byte difference to avoid signed div 2 on char = widechar. }
      Inc(Pointer(Rp),Pointer(SLiteralEnd)-Pointer(SLiteralStart)); { Again, byte difference. }
      if SLiteralEnd=Sp then
        break;
      SLiteralStart:=Sp;
      Inc(Rp,1+ord(Style=tlbsCRLF));
      if Assigned(Pointer(Result)) then
        begin
          if Style=tlbsCRLF then
            Rp[-2]:=#13;
          if Style=tlbsCR then
            Rp[-1]:=#13
          else
            Rp[-1]:=#10;
        end;
    until false;
    if Assigned(Pointer(Result)) then { Second pass finished. }
      break;
    if SLiteralStart=PChar(S) then { String is unchanged. }
      Exit(S);
    SetLength(Result,SizeUint(Pointer(Rp)-Pointer(Result)) div SizeOf(Char)); { Prepare second pass. }
  until false;
end;


{   IsValidIdent returns true if the first character of Ident is in:
    'A' to 'Z', 'a' to 'z' or '_' and the following characters are
    on of: 'A' to 'Z', 'a' to 'z', '0'..'9' or '_'    }

function IsValidIdent(const Ident: string; AllowDots: Boolean = False; StrictDots: Boolean = False): Boolean;
const
  Alpha = ['A'..'Z', 'a'..'z', '_'];
  AlphaNum = Alpha + ['0'..'9'];
  Dot = '.';
var
  First: Boolean;
  I, Len: Integer;
begin
  Len := Length(Ident);
  if Len < 1 then
    Exit(False);
  First := True;
  for I := 1 to Len do
  begin
    if First then
    begin
      Result := Ident[I] in Alpha;
      First := False;
    end
    else if AllowDots and (Ident[I] = Dot) then
    begin
      if StrictDots then
      begin
        Result := I < Len;
        First := True;
      end;
    end
    else
      Result := Ident[I] in AlphaNum;
    if not Result then
      Break;
  end;
end;

{   IntToStr returns a string representing the value of Value    }

type
  TDecimalDigitPair = packed array[0..1] of Char;
  PDecimalDigitPair = ^TDecimalDigitPair;

const
  DecimalDigitPairs: array[0..99] of TDecimalDigitPair = (
    ('0','0'),('0','1'),('0','2'),('0','3'),('0','4'),
    ('0','5'),('0','6'),('0','7'),('0','8'),('0','9'),
    ('1','0'),('1','1'),('1','2'),('1','3'),('1','4'),
    ('1','5'),('1','6'),('1','7'),('1','8'),('1','9'),
    ('2','0'),('2','1'),('2','2'),('2','3'),('2','4'),
    ('2','5'),('2','6'),('2','7'),('2','8'),('2','9'),
    ('3','0'),('3','1'),('3','2'),('3','3'),('3','4'),
    ('3','5'),('3','6'),('3','7'),('3','8'),('3','9'),
    ('4','0'),('4','1'),('4','2'),('4','3'),('4','4'),
    ('4','5'),('4','6'),('4','7'),('4','8'),('4','9'),
    ('5','0'),('5','1'),('5','2'),('5','3'),('5','4'),
    ('5','5'),('5','6'),('5','7'),('5','8'),('5','9'),
    ('6','0'),('6','1'),('6','2'),('6','3'),('6','4'),
    ('6','5'),('6','6'),('6','7'),('6','8'),('6','9'),
    ('7','0'),('7','1'),('7','2'),('7','3'),('7','4'),
    ('7','5'),('7','6'),('7','7'),('7','8'),('7','9'),
    ('8','0'),('8','1'),('8','2'),('8','3'),('8','4'),
    ('8','5'),('8','6'),('8','7'),('8','8'),('8','9'),
    ('9','0'),('9','1'),('9','2'),('9','3'),('9','4'),
    ('9','5'),('9','6'),('9','7'),('9','8'),('9','9')
  );

function DecimalString32(Value: Cardinal; Negative: Boolean): string;
var
  DigitCount, ResultLength, WriteIndex: Integer;
  P: PChar;
  Quotient, Remainder: Cardinal;
begin
  if Value>=10000 then
    if Value>=1000000 then
      if Value>=100000000 then
        DigitCount:=9+Ord(Value>=1000000000)
      else
        DigitCount:=7+Ord(Value>=10000000)
    else
      DigitCount:=5+Ord(Value>=100000)
  else if Value>=100 then
    DigitCount:=3+Ord(Value>=1000)
  else
    DigitCount:=1+Ord(Value>=10);
  ResultLength:=DigitCount+Ord(Negative);
  SetLength(Result,ResultLength);
  P:=PChar(Result);
  if Negative then
    P[0]:='-';
  WriteIndex:=ResultLength;
  while Value>=100 do
    begin
    Quotient:=Value div 100;
    Remainder:=Value-Quotient*100;
    Dec(WriteIndex,2);
    PDecimalDigitPair(@P[WriteIndex])^:=DecimalDigitPairs[Remainder];
    Value:=Quotient;
    end;
  if Value>=10 then
    begin
    Dec(WriteIndex,2);
    PDecimalDigitPair(@P[WriteIndex])^:=DecimalDigitPairs[Value];
    end
  else
    begin
    Dec(WriteIndex);
    P[WriteIndex]:=Char(Ord('0')+Value);
    end;
end;

function DecimalString64(Value: QWord; Negative: Boolean): string;
const
  ChunkBase = Cardinal(100000000);
var
  Chunk, ChunkQuotient, Remainder: Cardinal;
  DigitCount, ResultLength, WriteIndex: Integer;
  P: PChar;
  Quotient: QWord;
begin
  if Value<=High(Cardinal) then
    exit(DecimalString32(Cardinal(Value),Negative));

  if Value>=1000000000000000 then
    if Value>=1000000000000000000 then
      if Value>=10000000000000000000 then
        DigitCount:=20
      else
        DigitCount:=19
    else if Value>=10000000000000000 then
      DigitCount:=17+Ord(Value>=100000000000000000)
    else
      DigitCount:=16
  else if Value>=1000000000000 then
    if Value>=100000000000000 then
      DigitCount:=15
    else
      DigitCount:=13+Ord(Value>=10000000000000)
  else if Value>=10000000000 then
    DigitCount:=11+Ord(Value>=100000000000)
  else
    DigitCount:=10;
  ResultLength:=DigitCount+Ord(Negative);
  SetLength(Result,ResultLength);
  P:=PChar(Result);
  if Negative then
    P[0]:='-';
  WriteIndex:=ResultLength;
  while Value>High(Cardinal) do
    begin
    Quotient:=Value div ChunkBase;
    Chunk:=Cardinal(Value-Quotient*ChunkBase);
    ChunkQuotient:=Chunk div 100;
    Remainder:=Chunk-ChunkQuotient*100;
    Dec(WriteIndex,2);
    PDecimalDigitPair(@P[WriteIndex])^:=DecimalDigitPairs[Remainder];
    Chunk:=ChunkQuotient;
    ChunkQuotient:=Chunk div 100;
    Remainder:=Chunk-ChunkQuotient*100;
    Dec(WriteIndex,2);
    PDecimalDigitPair(@P[WriteIndex])^:=DecimalDigitPairs[Remainder];
    Chunk:=ChunkQuotient;
    ChunkQuotient:=Chunk div 100;
    Remainder:=Chunk-ChunkQuotient*100;
    Dec(WriteIndex,2);
    PDecimalDigitPair(@P[WriteIndex])^:=DecimalDigitPairs[Remainder];
    Chunk:=ChunkQuotient;
    Remainder:=Chunk;
    Dec(WriteIndex,2);
    PDecimalDigitPair(@P[WriteIndex])^:=DecimalDigitPairs[Remainder];
    Value:=Quotient;
    end;

  Chunk:=Cardinal(Value);
  while Chunk>=100 do
    begin
    ChunkQuotient:=Chunk div 100;
    Remainder:=Chunk-ChunkQuotient*100;
    Dec(WriteIndex,2);
    PDecimalDigitPair(@P[WriteIndex])^:=DecimalDigitPairs[Remainder];
    Chunk:=ChunkQuotient;
    end;
  if Chunk>=10 then
    begin
    Dec(WriteIndex,2);
    PDecimalDigitPair(@P[WriteIndex])^:=DecimalDigitPairs[Chunk];
    end
  else
    begin
    Dec(WriteIndex);
    P[WriteIndex]:=Char(Ord('0')+Chunk);
    end;
end;

function IntToStr(Value: Longint): string;
begin
  if Value<0 then
    Result:=DecimalString32(Cardinal(-(Int64(Value)+1))+1,True)
  else
    Result:=DecimalString32(Value,False);
end ;


function IntToStr(Value: int64): string;
begin
  if Value<0 then
    Result:=DecimalString64(QWord(-(Value+1))+1,True)
  else
    Result:=DecimalString64(Value,False);
end ;

function IntToStr(Value: QWord): string;
begin
  Result:=DecimalString64(Value,False);
end ;

function UIntToStr(Value: Int64): string;
begin
  Result:=UIntToStr(QWord(Value));
end;

function UIntToStr(Value: QWord): string;

begin
  result:=IntTostr(Value);
end;

function UIntToStr(Value: Cardinal): string;

begin
  Result:=DecimalString32(Value,False);
end;

{   IntToHex returns a string representing the hexadecimal value of Value   }

{$if defined(UNICODERTL) and defined(CPUX86_64)}
const HexPairs:array[0..255] of Cardinal=(
  $00300030,$00310030,$00320030,$00330030,$00340030,$00350030,$00360030,$00370030,
  $00380030,$00390030,$00410030,$00420030,$00430030,$00440030,$00450030,$00460030,
  $00300031,$00310031,$00320031,$00330031,$00340031,$00350031,$00360031,$00370031,
  $00380031,$00390031,$00410031,$00420031,$00430031,$00440031,$00450031,$00460031,
  $00300032,$00310032,$00320032,$00330032,$00340032,$00350032,$00360032,$00370032,
  $00380032,$00390032,$00410032,$00420032,$00430032,$00440032,$00450032,$00460032,
  $00300033,$00310033,$00320033,$00330033,$00340033,$00350033,$00360033,$00370033,
  $00380033,$00390033,$00410033,$00420033,$00430033,$00440033,$00450033,$00460033,
  $00300034,$00310034,$00320034,$00330034,$00340034,$00350034,$00360034,$00370034,
  $00380034,$00390034,$00410034,$00420034,$00430034,$00440034,$00450034,$00460034,
  $00300035,$00310035,$00320035,$00330035,$00340035,$00350035,$00360035,$00370035,
  $00380035,$00390035,$00410035,$00420035,$00430035,$00440035,$00450035,$00460035,
  $00300036,$00310036,$00320036,$00330036,$00340036,$00350036,$00360036,$00370036,
  $00380036,$00390036,$00410036,$00420036,$00430036,$00440036,$00450036,$00460036,
  $00300037,$00310037,$00320037,$00330037,$00340037,$00350037,$00360037,$00370037,
  $00380037,$00390037,$00410037,$00420037,$00430037,$00440037,$00450037,$00460037,
  $00300038,$00310038,$00320038,$00330038,$00340038,$00350038,$00360038,$00370038,
  $00380038,$00390038,$00410038,$00420038,$00430038,$00440038,$00450038,$00460038,
  $00300039,$00310039,$00320039,$00330039,$00340039,$00350039,$00360039,$00370039,
  $00380039,$00390039,$00410039,$00420039,$00430039,$00440039,$00450039,$00460039,
  $00300041,$00310041,$00320041,$00330041,$00340041,$00350041,$00360041,$00370041,
  $00380041,$00390041,$00410041,$00420041,$00430041,$00440041,$00450041,$00460041,
  $00300042,$00310042,$00320042,$00330042,$00340042,$00350042,$00360042,$00370042,
  $00380042,$00390042,$00410042,$00420042,$00430042,$00440042,$00450042,$00460042,
  $00300043,$00310043,$00320043,$00330043,$00340043,$00350043,$00360043,$00370043,
  $00380043,$00390043,$00410043,$00420043,$00430043,$00440043,$00450043,$00460043,
  $00300044,$00310044,$00320044,$00330044,$00340044,$00350044,$00360044,$00370044,
  $00380044,$00390044,$00410044,$00420044,$00430044,$00440044,$00450044,$00460044,
  $00300045,$00310045,$00320045,$00330045,$00340045,$00350045,$00360045,$00370045,
  $00380045,$00390045,$00410045,$00420045,$00430045,$00440045,$00450045,$00460045,
  $00300046,$00310046,$00320046,$00330046,$00340046,$00350046,$00360046,$00370046,
  $00380046,$00390046,$00410046,$00420046,$00430046,$00440046,$00450046,$00460046);
{$endif}

{ Allocate the exact result once and fill it through a raw pointer.  Writing
  Result[I] would ask the managed-string machinery to prove uniqueness for
  every digit; the pointer is safe here because Result has just been created
  and never escapes while it is filled. }
function HexToStrBuf(Value: QWord; Digits: integer): string;
const
  { a Char table: the sysconst HexDigits table holds AnsiChar, and on a
    unicode RTL every read through it paid a char-to-widechar conversion
    call per digit }
  HD: array[0..15] of Char =
    ('0','1','2','3','4','5','6','7','8','9','A','B','C','D','E','F');
var
  P: PChar;
  I, K, Significant, Remaining: integer;
begin
  If Digits<=0 then
    Digits:=1;
  { A full QWord width needs no leading-bit scan.  Sixteen digits are common
    for hashes, identifiers and diagnostics; rendering all eight bytes is
    also correct for a wider padded result. }
  if Digits>=16 then
    begin
      SetLength(Result,Digits);
      P:=PChar(Result);
      for K:=0 to Digits-17 do
        P[K]:='0';
      I:=Digits;
      for K:=1 to 8 do
        begin
          Dec(I,2);
{$if defined(UNICODERTL) and defined(CPUX86_64)}
          PCardinal(@P[I])^:=HexPairs[Byte(Value)];
{$else}
          P[I]:=HD[(Value shr 4) and 15];
          P[I+1]:=HD[Value and 15];
{$endif}
          Value:=Value shr 8;
        end;
      exit;
    end;
  if Value=0 then
    Significant:=1
  else
    Significant:=1+(BsrQWord(Value) shr 2);
  if Digits<Significant then
    Digits:=Significant;
  SetLength(Result,Digits);
  P:=PChar(Result);
  for K:=0 to Digits-Significant-1 do
    P[K]:='0';
  I:=Digits;
  Remaining:=Significant;
  { two nibbles per step halves the loop overhead }
  while Remaining>=2 do
    begin
      Dec(I,2);
{$if defined(UNICODERTL) and defined(CPUX86_64)}
      PCardinal(@P[I])^:=HexPairs[Byte(Value)];
{$else}
      P[I]:=HD[(Value shr 4) and 15];
      P[I+1]:=HD[Value and 15];
{$endif}
      Value:=Value shr 8;
      Dec(Remaining,2);
    end;
  if Remaining<>0 then
    begin
      Dec(I);
      P[I]:=HD[Value and 15];
    end;
end;

function IntToHex(Value: Longint; Digits: integer): string;
{$if defined(UNICODERTL) and defined(CPUX86_64)}
var P: PCardinal;
{$endif}
begin
{$if defined(UNICODERTL) and defined(CPUX86_64)}
  if Digits=8 then
    begin
      SetLength(Result,8);
      P:=Pointer(Result);
      P[0]:=HexPairs[Cardinal(Value) shr 24];
      P[1]:=HexPairs[(Cardinal(Value) shr 16) and 255];
      P[2]:=HexPairs[(Cardinal(Value) shr 8) and 255];
      P[3]:=HexPairs[Cardinal(Value) and 255];
      exit;
    end;
{$endif}
  { the old code shifted the 32-bit value logically: negatives render
    eight significant digits, not sixteen }
  Result:=HexToStrBuf(Cardinal(Value),Digits);
end;

function IntToHex(Value: int64; Digits: integer): string;
begin
  Result:=HexToStrBuf(QWord(Value),Digits);
end;

function IntToHex(Value: QWord; Digits: integer): string;
begin
  Result:=HexToStrBuf(Value,Digits);
end;

function IntToHex(Value: Int8): string;
begin
  Result:=IntToHex(LongInt(Value) and $ff, 2*SizeOf(Int8));
end;

function IntToHex(Value: UInt8): string;
begin
  Result:=IntToHex(Value, 2*SizeOf(UInt8));
end;

function IntToHex(Value: Int16): string;
begin
  Result:=IntToHex(LongInt(Value) and $ffff, 2*SizeOf(Int16));
end;

function IntToHex(Value: UInt16): string;
begin
  Result:=IntToHex(Value, 2*SizeOf(UInt16));
end;

function IntToHex(Value: Int32): string;
begin
  Result:=IntToHex(Value, 2*SizeOf(Int32));
end;

function IntToHex(Value: UInt32): string;
begin
  Result:=IntToHex(LongInt(Value), 2*SizeOf(UInt32));
end;

function IntToHex(Value: Int64): string;
begin
  Result:=IntToHex(Value, 2*SizeOf(Int64));
end;

function IntToHex(Value: UInt64): string;
begin
  Result:=IntToHex(Value, 2*SizeOf(UInt64));
end;

{ Direct integer parser with Delphi semantics: leading spaces, a sign,
  a hex prefix ($, x, X, 0x) and digits, nothing else.  The former Val
  route copied the string into a stack ShortString and walked the
  all-bases parser per call; it also accepted the FPC-only %/& prefixes
  and tabs that Delphi rejects. }
function TryStrToUInt64Core(const s: string; out U: QWord; out Neg, Hex: Boolean): boolean; inline;
var
  P, PEnd, PDigits: PChar;
  D: Cardinal;
begin
  Result := false;
  U := 0;
  Neg := false;
  Hex := false;
  P := PChar(Pointer(s));
  PEnd := P + Length(s);
  while (P < PEnd) and (P^ = ' ') do
    Inc(P);
  if P < PEnd then
    case P^ of
      '-': begin
             Neg := true;
             Inc(P);
           end;
      '+': Inc(P);
    end;
  if P < PEnd then
    case P^ of
      '$', 'x', 'X':
        begin
          Hex := true;
          Inc(P);
        end;
      '0':
        if (P + 1 < PEnd) and ((P[1] = 'x') or (P[1] = 'X')) then
          begin
            Hex := true;
            Inc(P, 2);
          end;
    end;
  if P >= PEnd then
    exit;
  PDigits := P;
  if Hex then
    repeat
      D := Cardinal(Ord(P^));
      case P^ of
        '0'..'9': Dec(D, Ord('0'));
        'A'..'F': Dec(D, Ord('A') - 10);
        'a'..'f': Dec(D, Ord('a') - 10);
      else
        begin
          { Delphi treats an embedded NUL as the end of numeric input, but a
            NUL before the first digit is still not a number. }
          if (P^ = #0) and (P > PDigits) then
            exit(true);
          exit;
        end;
      end;
      if U > (High(QWord) shr 4) then
        exit;
      U := (U shl 4) or D;
      Inc(P);
    until P >= PEnd
  else
    repeat
      D := Cardinal(Ord(P^)) - Cardinal(Ord('0'));
      if D > 9 then
        begin
          if (P^ = #0) and (P > PDigits) then
            exit(true);
          exit;
        end;
      { the cutoff test folds overflow detection into two compares }
      if (U > High(QWord) div 10) or
         ((U = High(QWord) div 10) and (D > Cardinal(High(QWord) mod 10))) then
        exit;
      U := U * 10 + D;
      Inc(P);
    until P >= PEnd;
  Result := true;
end;

function TryStrToInt(const s: string; out i : Longint) : boolean;
var
  U: QWord;
  Neg, Hex: Boolean;
begin
  i := 0;
  Result := TryStrToUInt64Core(s, U, Neg, Hex);
  if not Result then
    exit;
  if Hex then
    begin
      { hex reinterprets the full unsigned range ($FFFFFFFF = -1) and a
        negative hex wraps modulo 2^32: Delphi accepts -$80000001 as
        2147483647 }
      if U > QWord($FFFFFFFF) then
        exit(false);
      if Neg then
        i := Longint(Cardinal(0) - Cardinal(U))
      else
        i := Longint(U);
    end
  else if Neg then
    begin
      if U > QWord($80000000) then
        exit(false);
      i := Longint(0 - U);
    end
  else
    begin
      if U > QWord($7FFFFFFF) then
        exit(false);
      i := Longint(U);
    end;
end;


{   StrToInt converts the string S to an integer value,
    if S does not represent a valid integer value EConvertError is raised  }
function StrToInt(const S: string): Longint;
begin
  if not(TryStrToInt(s,Result)) then
    raise EConvertError.createfmt(SInvalidInteger,[S]);
end;

function StrToInt64(const S: string): int64;
begin
  if not(TryStrToInt64(s,Result)) then
    raise EConvertError.createfmt(SInvalidInteger,[S]);
end;

function TryDecimalInt64(const S: string; out Value: Int64): Boolean;
var
  Accumulator, Cutoff: QWord;
  CutLimit, Digit: Cardinal;
  Index, Len: SizeInt;
  Negative: Boolean;
begin
  Result:=False;
  Len:=Length(S);
  if Len=0 then
    Exit;
  Index:=1;
  Negative:=S[Index]='-';
  if Negative then
    begin
    Inc(Index);
    if Index>Len then
      Exit;
    CutLimit:=8;
    end
  else
    CutLimit:=7;
  Cutoff:=QWord(High(Int64)) div 10;
  Accumulator:=0;
  while Index<=Len do
    begin
    Digit:=Ord(S[Index])-Ord('0');
    if Digit>9 then
      Exit;
    if (Accumulator>Cutoff) or
       ((Accumulator=Cutoff) and (Digit>CutLimit)) then
      Exit;
    Accumulator:=Accumulator*10+Digit;
    Inc(Index);
    end;
  if Negative then
    if Accumulator=QWord(High(Int64))+1 then
      Value:=Low(Int64)
    else
      Value:=-Int64(Accumulator)
  else
    Value:=Int64(Accumulator);
  Result:=True;
end;

function TryStrToInt64(const s: string; Out i : int64) : boolean;
var
  U: QWord;
  Neg, Hex: Boolean;
begin
  { plain decimal is the dominant shape: the specialized scanner decides
    it without the sign/prefix dispatch; everything it rejects (spaces,
    +, hex prefixes, garbage) falls through to the general core }
  if TryDecimalInt64(s, i) then
    exit(true);
  i := 0;
  Result := TryStrToUInt64Core(s, U, Neg, Hex);
  if not Result then
    exit;
  if Hex then
    begin
      { hex reinterprets the full unsigned range; negative hex wraps }
      if Neg then
        i := Int64(QWord(0) - U)
      else
        i := Int64(U);
    end
  else if Neg then
    begin
      if U > QWord($8000000000000000) then
        exit(false);
      i := Int64(0 - U);
    end
  else
    begin
      if U > QWord($7FFFFFFFFFFFFFFF) then
        exit(false);
      i := Int64(U);
    end;
end;

function StrToQWord(const s: string): QWord;
begin
  if not(TryStrToQWord(s,Result)) then
    raise EConvertError.createfmt(SInvalidInteger,[S]);
end;

function StrToUInt64(const s: string): UInt64;
begin
  result:=StrToQWord(s);
end;

function StrToDWord(const s: string): DWord;
begin
  if not(TryStrToDWord(s,Result)) then
    raise EConvertError.createfmt(SInvalidInteger,[S]);
end;

function TryStrToDWord(const s: string; Out D: DWord): boolean;
var
  U: QWord;
  Neg, Hex: Boolean;
begin
  Result:=TryStrToUInt64Core(s,U,Neg,Hex) and not Neg and (U<=High(DWord));
  if Result then
    D:=DWord(U);
end;

function StrToUInt(const s: string): Cardinal;
begin
  StrToUInt:=StrToDWord(s);
end;

function TryStrToUInt(const s: string; out C: Cardinal): Boolean;
begin
  TryStrToUInt:=TryStrToDWord(s, C);
end;

function TryStrToQWord(const s: string; Out Q: QWord): boolean;
var
  U: QWord;
  Neg, Hex: Boolean;
begin
  Result:=TryStrToUInt64Core(s,U,Neg,Hex) and not Neg;
  if Result then
    Q:=U;
end;

function TryStrToUInt64(const s: string; Out u: UInt64): boolean;
begin
  result:=TryStrToQWord(s,u);
end;

{   StrToIntDef converts the string S to an integer value,
    Default is returned in case S does not represent a valid integer value  }
function StrToIntDef(const S: string; Default: Longint): Longint;
begin
  if not(TryStrToInt(s,Result)) then
    result := Default;
end;

{   StrToDWordDef converts the string S to an DWord value,
    Default is returned in case S does not represent a valid DWord value  }
function StrToDWordDef(const S: string; Default: DWord): DWord;
begin
  if not(TryStrToDWord(s,Result)) then
    result := Default;
end;

function StrToUIntDef(const S: string; Default: Cardinal): Cardinal;
begin
  Result:=StrToDWordDef(S, Default);
end;

{   StrToInt64Def converts the string S to an int64 value,
    Default is returned in case S does not represent a valid int64 value  }
function StrToInt64Def(const S: string; Default: int64): int64;
begin
  if not(TryStrToInt64(s,Result)) then
    result := Default;
end;

{   StrToQWordDef converts the string S to an QWord value,
    Default is returned in case S does not represent a valid QWord value  }
function StrToQWordDef(const S: string; Default: QWord): QWord;
begin
  if not(TryStrToQWord(s,Result)) then
    result := Default;
end;

function StrToUInt64Def(const S: string; Default: UInt64): UInt64;
begin
  result:=StrToQWordDef(S,Default);
end;

{   LoadStr returns the string resource Ident.   }

function LoadStr(Ident: integer): string;
begin
  result:='';
end;

{   FmtLoadStr returns the string resource Ident and formats it accordingly   }


function FmtLoadStr(Ident: integer; const Args: array of const): string;
begin
  result:='';
end;

Const
  feInvalidFormat   = 1;
  feMissingArgument = 2;
  feInvalidArgIndex = 3;

{$ifdef fmtdebug}
Procedure Log (Const S: String);
begin
 Writeln (S);
end;
{$endif}


Procedure DoFormatError (ErrCode : Longint;const fmt:ansistring);
Var
  S : String;
begin
  //!! must be changed to contain format string...
  S:=fmt;
  Case ErrCode of
   feInvalidFormat : raise EConvertError.Createfmt(SInvalidFormat,[s]);
   feMissingArgument : raise EConvertError.Createfmt(SArgumentMissing,[s]);
   feInvalidArgIndex : raise EConvertError.Createfmt(SInvalidArgIndex,[s]);
 end;
end;

{ we've no templates, but with includes we can simulate this :) }

{$macro on}
{$define INFORMAT}
{$define TFormatString:=ansistring}
{$define TFormatChar:=AnsiChar}

Function Format (Const Fmt : AnsiString; const Args : Array of const; const FormatSettings: TFormatSettings) : AnsiString;
{$i sysformt.inc}

{$undef TFormatString}
{$undef TFormatChar}
{$undef INFORMAT}
{$macro off}

Function Format (Const Fmt : AnsiString; const Args : Array of const) : AnsiString;

begin
  Result:=Format(Fmt,Args,DefaultFormatSettings);
end;

function SafeFormat (const Fmt: AnsiString;const Args: array of const): UTF8String;

begin
  Result:=SafeFormat(Fmt,Args,DefaultFormatSettings);
end;

function SafeFormat (const Fmt: AnsiString;const Args: array of const; const FormatSettings: TFormatSettings): UTF8String;

begin
  try
    Result:=Format(Fmt,Args,FormatSettings);
  except
    On E : Exception do
      Result:='Error "'+E.ClassName+'" during format('''+Fmt+''',['+ArrayOfConstToStr(Args,',','{','}')+']) : '+E.Message;
  end;
end;

Function FormatBuf (Var Buffer; BufLen : Cardinal; Const Fmt; fmtLen : Cardinal; Const Args : Array of const; Const FormatSettings: TFormatSettings) : Cardinal;

Var S,F : AnsiString;

begin
  Setlength(F,fmtlen);
  if fmtlen > 0 then
    Move(fmt,F[1],fmtlen);
  S:=Format (F,Args,FormatSettings);
  If Cardinal(Length(S))<Buflen then
    Result:=Length(S)
  else
    Result:=Buflen;
  Move(S[1],Buffer,Result);
end;

Function FormatBuf (Var Buffer; BufLen : Cardinal;
                     Const Fmt; fmtLen : Cardinal;
                     Const Args : Array of const) : Cardinal;

begin
  Result:=FormatBuf(Buffer,BufLen,Fmt,FmtLen,Args,DefaultFormatSettings);
end;

Procedure FmtStr(Var Res: string; const Fmt : string; Const args: Array of const; Const FormatSettings: TFormatSettings);

begin
  Res:=Format(fmt,Args,FormatSettings);
end;

Procedure FmtStr(Var Res: String; Const Fmt : String; Const args: Array of const);

begin
  FmtStr(Res,Fmt,Args,DefaultFormatSettings);
end;


Function StrFmt(Buffer,Fmt : PChar; Const args: Array of const) : PChar;

begin
  Result:=StrFmt(Buffer,Fmt,Args,DefaultFormatSettings);
end;

Function StrFmt(Buffer,Fmt : PChar; Const Args: Array of const; Const FormatSettings: TFormatSettings): PChar;

Var
  Len : Integer;

begin
{$if SIZEOF(Char)=2}
  Len:=UnicodeFormatBuf(Buffer^,Maxint,Fmt^,strlen(fmt),args,FormatSettings);
{$ELSE}
  Len:=FormatBuf(Buffer^,Maxint,Fmt^,strlen(fmt),args,FormatSettings);
{$ENDIF}
  Buffer[Len]:=#0;
  Result:=Buffer;
end;

Function StrLFmt(Buffer : PChar; Maxlen : Cardinal;Fmt : PChar; Const args: Array of const) : PChar;

begin
  Result:=StrLFmt(Buffer,MaxLen,Fmt,Args,DefaultFormatSettings);
end;

Function StrLFmt(Buffer : PChar; Maxlen : Cardinal;Fmt : PChar; Const args: Array of const; Const FormatSettings: TFormatSettings) : PChar;

var
  Len : integer;

begin
  {$if SIZEOF(Char)=2}
  Len:=UnicodeFormatBuf(Buffer^,MaxLen,Fmt^,strlen(fmt),args,FormatSettings);
  {$ELSE}
  Len:=FormatBuf(Buffer^,MaxLen,Fmt^,strlen(fmt),args,FormatSettings);
  {$ENDIF}
  Buffer[Len]:=#0;
  Result:=Buffer;
end;

{$ifndef FPUNONE}

{ The text the conversion itself wants: the ends trimmed, the decimal separator
  replaced by a point, and narrowed to the ShortString that Val takes anyway on
  the way to val_real.  Nothing is allocated on the way - the trim is a pair of
  bounds rather than a copy, the separator becomes a point in the buffer
  instead of in a copy-on-write of the caller's string, and the narrowing is
  the one pass over the text there is.

  False is the answer the separator rules gave before any conversion was
  attempted: a thousand separator in the text, or a point where the locale
  separator is not a point.  The caller then leaves the value alone, as it did
  before.  Text that cannot go into the buffer at all - a character outside
  ASCII, or more characters than a ShortString holds - comes back as an empty
  buffer, and so does text that is nothing but whitespace: the conversion
  refuses those and zeroes the value, which is what it did with them before. }
Function FloatTextToBuffer(Const S: String; Const FormatSettings: TFormatSettings;
  Out Buf: ShortString): Boolean;

Var
  I,L,Lo,Hi,N,P : Integer;
  C,DS,TS : Char;
  Src : PChar;

Begin
  DS:=FormatSettings.DecimalSeparator;
  TS:=FormatSettings.ThousandSeparator;
  L:=Length(S);
  //ThousandSeparator not allowed as by Delphi specs
  if TS<>DS then
    if Pos(TS,S)<>0 then
      exit(False);
  P:=0;
  if DS<>'.' then
    begin
      if Pos('.',S)<>0 then
        exit(False);
      P:=Pos(DS,S);   { the first one, as before, and only that one }
    end;
  { the same ends Trim() would have cut.  The character that becomes the point
    is not whitespace any more, whatever it was before, so the trim stops
    there - which is what trimming after the replacement did. }
  Lo:=1;
  while (Lo<=L) and (Lo<>P) and (S[Lo]<=' ') do
    Inc(Lo);
  Hi:=L;
  while (Hi>=Lo) and (Hi<>P) and (S[Hi]<=' ') do
    Dec(Hi);
  N:=Hi-Lo+1;
  if N>High(Buf) then
    N:=0;
  Buf[0]:=AnsiChar(0);
  Result:=True;
  if N<=0 then
    exit;
  Src:=PChar(Pointer(S))+(Lo-1);
  for I:=0 to N-1 do
    begin
      C:=Src[I];
      if Ord(C)>$7f then
        exit;   { val_real knows ASCII only, and the empty buffer says so }
      Buf[I+1]:=AnsiChar(Ord(C));
    end;
  if P>0 then
    Buf[P-Lo+1]:='.';
  Buf[0]:=AnsiChar(N);
End;

Function InternalTextToFloat(Const S: String; Out Value; ValueType: TFloatValue;
  Const FormatSettings: TFormatSettings): Boolean;

Var
  E : Integer;
  Buf : ShortString;

Begin
  if S = '' then
    exit(false);
  if not FloatTextToBuffer(S,FormatSettings,Buf) then
    exit(false);
  try
    case ValueType of
      fvCurrency:
        Val(Buf,Currency(Value),E);
      fvExtended:
        Val(Buf,Extended(Value),E);
      fvDouble:
        Val(Buf,Double(Value),E);
      fvSingle:
        Val(Buf,Single(Value),E);
      fvComp:
        Val(Buf,Comp(Value),E);
      fvReal:
        Val(Buf,Real(Value),E);
    end;
  { on x87, a floating point exception may be pending in case of an invalid
    input value -> trigger it now }
{$if defined(cpui386) or (defined(cpux86_64) and not(defined(win64))) or defined(cpui8086)}
    asm
      fwait
    end;
{$endif}
  except
    E:=1;
  end;
  Result:=(E=0);
End;

Function InternalTextToFloat(Const S: String; Out Value: Extended;
  Const FormatSettings: TFormatSettings): Boolean;

Var
  E : Integer;
  Buf : ShortString;
Begin
  if S = '' then
    exit(false);
  if not FloatTextToBuffer(S,FormatSettings,Buf) then
    exit(false);
  try
    Val(Buf,Value,E);
  { on x87, a floating point exception may be pending in case of an invalid
    input value -> trigger it now }
{$if defined(cpui386) or (defined(cpux86_64) and not(defined(win64))) or defined(cpui8086)}
    asm
      fwait
    end;
{$endif}
  except
    E:=1;
  end;
  Result:=(E=0);
End;

{$IF SIZEOF(CHAR)=2}

Function TextToFloat(Buffer: PAnsiChar; Out Value; ValueType: TFloatValue): Boolean;

begin
  Result:=TextToFloat(Buffer,Value,ValueType,DefaultFormatSettings);
end;

Function TextToFloat(Buffer: PAnsiChar; Out Value; ValueType: TFloatValue; Const FormatSettings: TFormatSettings): Boolean;

Var
  E,P : Integer;
  S : AnsiString;

Begin
  S:=StrPas(Buffer);
  //ThousandSeparator not allowed as by Delphi specs
  if (FormatSettings.ThousandSeparator <> FormatSettings.DecimalSeparator) and
     (Pos(FormatSettings.ThousandSeparator, S) <> 0) then
    begin
      Result := False;
      Exit;
    end;
  if (FormatSettings.DecimalSeparator <> '.') and
     (Pos('.', S) <>0) then
    begin
      Result := False;
      Exit;
    end;

  P:=Pos(FormatSettings.DecimalSeparator,S);
  If (P<>0) Then
    S[P] := '.';
  s:=Trim(s);
  try
    case ValueType of
      fvCurrency:
        Val(S,Currency(Value),E);
      fvExtended:
        Val(S,Extended(Value),E);
      fvDouble:
        Val(S,Double(Value),E);
      fvSingle:
        Val(S,Single(Value),E);
      fvComp:
        Val(S,Comp(Value),E);
      fvReal:
        Val(S,Real(Value),E);
    end;
  { on x87, a floating point exception may be pending in case of an invalid
    input value -> trigger it now }
{$if defined(cpui386) or (defined(cpux86_64) and not(defined(win64))) or defined(cpui8086)}
    asm
      fwait
    end;
{$endif}
  except
    E:=1;
  end;
  Result:=(E=0);
End;
{$ENDIF}

Function StrToFloat(Const S: String): Extended;

begin
  Result:=StrToFloat(S,DefaultFormatSettings);
end;

Function StrToFloat(Const S : String; Const FormatSettings: TFormatSettings) : Extended;

Begin
  If Not InternalTextToFloat(S,Result,FormatSettings) then
    Raise EConvertError.createfmt(SInValidFLoat,[S]);
End;

function StrToFloatDef(const S: string; const Default: Extended): Extended;

begin
  Result:=StrToFloatDef(S,Default,DefaultFormatSettings);
end;

Function StrToFloatDef(Const S: String; Const Default: Extended; Const FormatSettings: TFormatSettings): Extended;

begin
   if not InternalTextToFloat(S,Result,fvExtended,FormatSettings) then
     Result:=Default;
end;

Function TextToFloat(Buffer: PChar; Out Value: Extended; Const FormatSettings: TFormatSettings): Boolean;
begin
  Result := InternalTextToFloat(StrPas(Buffer), Value, FormatSettings);
End;


Function TextToFloat(Buffer: PChar; Out Value: Extended): Boolean;

begin
  Result:=InternalTextToFloat(StrPas(Buffer),Value,DefaultFormatSettings);
end;

Function TextToFloat(Buffer: PChar; Out Value; ValueType: TFloatValue): Boolean;

begin
  Result:=TextToFloat(Buffer,Value,ValueType,DefaultFormatSettings);
end;

Function TextToFloat(Buffer: PChar; Out Value; ValueType: TFloatValue; Const FormatSettings: TFormatSettings): Boolean;
Begin
  Result := InternalTextToFloat(StrPas(Buffer), Value, ValueType, FormatSettings);
End;

Function TryStrToFloat(Const S : String; Out Value: Single): Boolean;

begin
  Result:=TryStrToFloat(S,Value,DefaultFormatSettings);
end;

Function TryStrToFloat(Const S : String; Out Value: Single; Const FormatSettings: TFormatSettings): Boolean;
Begin
  Result := InternalTextToFloat(S, Value, fvSingle,FormatSettings);
End;

Function TryStrToFloat(Const S : String; Out Value: Double): Boolean;

begin
  Result:=TryStrToFloat(S,Value,DefaultFormatSettings);
end;

Function TryStrToFloat(Const S : String; Out Value: Double; Const FormatSettings: TFormatSettings): Boolean;
Begin
  Result := InternalTextToFloat(S, Value, fvDouble,FormatSettings);
End;

{$ifdef FPC_HAS_TYPE_EXTENDED}
Function TryStrToFloat(Const S : String; Out Value: Extended): Boolean;

begin
  Result:=TryStrToFloat(S,Value,DefaultFormatSettings);
end;

Function TryStrToFloat(Const S : String; Out Value: Extended; Const FormatSettings: TFormatSettings): Boolean;
Begin
  Result := InternalTextToFloat(S, Value,FormatSettings);
End;
{$endif FPC_HAS_TYPE_EXTENDED}


const
{$ifdef FPC_HAS_TYPE_EXTENDED}
  maxdigits = 17;
{$else}
  maxdigits = 15;
{$endif}

Function FloatToStrFIntl(const Value; format: TFloatFormat; Precision, Digits: Integer; ValueType: TFloatValue; Const FormatSettings: TFormatSettings): String;
Var
  P, Q: Integer;
  Negative: Boolean;
  DS: Char;
  GeneralText: ShortString;

  procedure SetAsciiResult(const Source: ShortString);
  var
    I, L: SizeInt;
{$if SizeOf(Char)=2}
    Pair: Word;
{$endif}
  begin
{$if SizeOf(Char)=2}
    L:=Length(Source);
    SetLength(Result,L);
    I:=0;
  {$if defined(CPUX86_64) and defined(ENDIAN_LITTLE)}
    while I+1<L do
      begin
      Pair:=PWord(@Source[I+1])^;
      PCardinal(@Result[I+1])^:=Cardinal(Pair and $ff) or
        (Cardinal(Pair and $ff00) shl 8);
      Inc(I,2);
      end;
  {$endif}
    while I<L do
      begin
      Result[I+1]:=Char(Byte(Source[I+1]));
      Inc(I);
      end;
{$else}
    Result:=Source;
{$endif}
  end;

  procedure SetGeneralResult(const Source: ShortString);
  var
    C: AnsiChar;
    DecimalPos,DigitIndex,DigitLimit,DotPos,EPos,I,OutPos,StartPos: Integer;
    Exponent,ExponentDigits,ExponentValue: Integer;
    Negative,NonZero: Boolean;
    Output: ShortString;

    procedure Put(C: AnsiChar); inline;
    begin
      Inc(OutPos);
      Output[OutPos]:=C;
    end;

    procedure PutMantissaDigit;
    begin
      while (DigitIndex<DigitLimit) and (Source[DigitIndex]='.') do
        Inc(DigitIndex);
      if DigitIndex<DigitLimit then
        begin
        Put(Source[DigitIndex]);
        Inc(DigitIndex);
        end
      else
        Put('0');
    end;

  begin
    StartPos:=1;
    while (StartPos<=Length(Source)) and (Source[StartPos]=' ') do
      Inc(StartPos);
    DotPos:=0;
    EPos:=0;
    for I:=StartPos to Length(Source) do
      if Source[I]='.' then
        DotPos:=I
      else if Source[I]='E' then
        begin
        EPos:=I;
        break;
        end;
    if (DotPos=0) or (EPos=0) then
      begin
      Output[0]:=AnsiChar(Length(Source)-StartPos+1);
      for I:=StartPos to Length(Source) do
        Output[I-StartPos+1]:=Source[I];
      SetAsciiResult(Output);
      exit;
      end;

    Negative:=Source[StartPos]='-';
    if Negative then
      Inc(StartPos);
    Exponent:=0;
    for I:=EPos+2 to Length(Source) do
      Exponent:=Exponent*10+Ord(Source[I])-Ord('0');
    if Source[EPos+1]='-' then
      Exponent:=-Exponent;

    DigitLimit:=EPos;
    while (DigitLimit>StartPos) and
          ((Source[DigitLimit-1]='0') or (Source[DigitLimit-1]='.')) do
      Dec(DigitLimit);
    NonZero:=False;
    for I:=StartPos to DigitLimit-1 do
      if (Source[I]>='1') and (Source[I]<='9') then
        begin
        NonZero:=True;
        break;
        end;
    if not NonZero then
      begin
      SetAsciiResult('0');
      exit;
      end;

    OutPos:=0;
    DecimalPos:=0;
    if Negative then
      Put('-');
    DigitIndex:=StartPos;
    if (Exponent>=-4) and (Exponent<EPos-DotPos) then
      if Exponent>=0 then
        begin
        for I:=0 to Exponent do
          PutMantissaDigit;
        while (DigitIndex<DigitLimit) and (Source[DigitIndex]='.') do
          Inc(DigitIndex);
        if DigitIndex<DigitLimit then
          begin
          Put('.');
          DecimalPos:=OutPos;
          while DigitIndex<DigitLimit do
            begin
            C:=Source[DigitIndex];
            Inc(DigitIndex);
            if C<>'.' then
              Put(C);
            end;
          end;
        end
      else
        begin
        Put('0');
        Put('.');
        DecimalPos:=OutPos;
        for I:=1 to -Exponent-1 do
          Put('0');
        while DigitIndex<DigitLimit do
          begin
          C:=Source[DigitIndex];
          Inc(DigitIndex);
          if C<>'.' then
            Put(C);
          end;
        end
    else
      begin
      PutMantissaDigit;
      while (DigitIndex<DigitLimit) and (Source[DigitIndex]='.') do
        Inc(DigitIndex);
      if DigitIndex<DigitLimit then
        begin
        Put('.');
        DecimalPos:=OutPos;
        while DigitIndex<DigitLimit do
          begin
          C:=Source[DigitIndex];
          Inc(DigitIndex);
          if C<>'.' then
            Put(C);
          end;
        end;
      Put('E');
      ExponentValue:=Exponent;
      if ExponentValue<0 then
        begin
        Put('-');
        ExponentValue:=-ExponentValue;
        end;
      ExponentDigits:=1;
      I:=ExponentValue;
      while I>=10 do
        begin
        I:=I div 10;
        Inc(ExponentDigits);
        end;
      Inc(OutPos,ExponentDigits);
      I:=OutPos;
      repeat
        Output[I]:=AnsiChar(Ord('0')+ExponentValue mod 10);
        ExponentValue:=ExponentValue div 10;
        Dec(I);
      until ExponentValue=0;
      end;
    Output[0]:=AnsiChar(OutPos);
    SetAsciiResult(Output);
    if DecimalPos<>0 then
      Result[DecimalPos]:=DS;
  end;

  function RemoveLeadingNegativeSign(var AValue: String): Boolean;
  // removes negative sign in case when result is zero eg. -0.00
  var
    i: PtrInt;
    TS: Char;
    StartPos: PtrInt;
  begin
    Result := False;
    if Format = ffCurrency then
      StartPos := 1
    else
      StartPos := 2;
    TS := FormatSettings.ThousandSeparator;
    for i := StartPos to length(AValue) do
    begin
      Result := (AValue[i] = '0') or (AValue[i] = DS) or
        (AValue[i] = 'E') or (AValue[i] = '+') or (AValue[i] = TS);
      if not Result then
        break;
    end;
    if (Result) and (Format <> ffCurrency) then
      Delete(AValue, 1, 1);
  end;

Begin
  DS:=FormatSettings.DecimalSeparator;
  Case format Of

    ffGeneral:

      Begin
        case ValueType of
          fvCurrency:
              If (Precision = -1) Or (Precision > 19) Then Precision := 19;
          else
              If (Precision = -1) Or (Precision > maxdigits) Then Precision := maxdigits;
        end;
        { First convert to scientific format, with correct precision }
        case ValueType of
          fvDouble:
            Str(Double(Extended(Aligned(Value))):precision+7, GeneralText);
          fvSingle:
            Str(Single(Extended(Aligned(Value))):precision+6, GeneralText);
          fvCurrency:
            Str(Currency(Aligned(Value)):precision+6, GeneralText);
          else
            Str(Extended(Aligned(Value)):precision+8, GeneralText);
        end;
        SetGeneralResult(GeneralText);
      End;

    ffExponent:

      Begin
        If (Precision = -1) Or (Precision > maxdigits) Then Precision := maxdigits;
        case ValueType of
          fvDouble:
            Str(Double(Extended(Aligned(Value))):Precision+7, Result);
          fvSingle:
            Str(Single(Extended(Aligned(Value))):Precision+6, Result);
          fvCurrency:
            Str(Currency(Aligned(Value)):Precision+6, Result);
          else
            Str(Extended(Aligned(Value)):Precision+8, Result);
        end;
        { Delete leading spaces with a single move. }
        P:=1;
        Q:=Length(Result);
        while (P<=Q) and (Result[P]=' ') do
          Inc(P);
        if P>1 then
          System.Delete(Result,1,P-1);

        if (Result[1]='-') and
          { not Nan etc.? }
          (Result[3]='.') then
          Result[3] := DS
        else if Result[2]='.' then
          Result[2] := DS;

        P:=Pos('E',Result);
        if P <> 0 then
          begin
            Inc(P, 2);
            if Digits > 4 then
              Digits:=4;
            Digits:=Length(Result) - P - Digits + 1;
            if Digits < 0 then
              insert(copy('0000',1,-Digits),Result,P)
            else
              while (Digits > 0) and (Result[P] = '0') do
                begin
                  System.Delete(Result, P, 1);
                  if P > Length(Result) then
                    begin
                      System.Delete(Result, P - 2, 2);
                      break;
                    end;
                  Dec(Digits);
                end;
          end;
      End;

    ffFixed:

      Begin
        If Digits = -1 Then Digits := 2
        Else If Digits > 18 Then Digits := 18;
        case ValueType of
          fvDouble:
            Str(Double(Extended(Aligned(Value))):0:Digits, Result);
          fvSingle:
            Str(Single(Extended(Aligned(Value))):0:Digits, Result);
          fvCurrency:
            Str(Currency(Aligned(Value)):0:Digits, Result);
          else
            Str(Extended(Aligned(Value)):0:Digits, Result);
        end;
        If Result[1] = ' ' Then
          System.Delete(Result, 1, 1);
        P := Pos('.', Result);
        If P <> 0 Then Result[P] := DS;
      End;

    ffNumber:

      Begin
        If Digits = -1 Then Digits := 2
        Else If Digits > maxdigits Then Digits := maxdigits;
        case ValueType of
          fvDouble:
            Str(Double(Extended(Aligned(Value))):0:Digits, Result);
          fvSingle:
            Str(Single(Extended(Aligned(Value))):0:Digits, Result);
          fvCurrency:
            Str(Currency(Aligned(Value)):0:Digits, Result);
          else
            Str(Extended(Aligned(Value)):0:Digits, Result);
        end;
        If Result[1] = ' ' Then System.Delete(Result, 1, 1);
        P := Pos('.', Result);
        If P <> 0 Then
          Result[P] := DS
        else
          P := Length(Result)+1;
        Dec(P, 3);
        While (P > 1) Do
        Begin
          If (Result[P - 1] <> '-') And (FormatSettings.ThousandSeparator <> #0) Then
            Insert(FormatSettings.ThousandSeparator, Result, P);
          Dec(P, 3);
        End;
      End;

    ffCurrency:

      Begin
        If Digits = -1 Then Digits := FormatSettings.CurrencyDecimals
        Else If Digits > 18 Then Digits := 18;
        case ValueType of
          fvDouble:
            Str(Double(Extended(Aligned(Value))):0:Digits, Result);
          fvSingle:
            Str(Single(Extended(Aligned(Value))):0:Digits, Result);
          fvCurrency:
            Str(Currency(Aligned(Value)):0:Digits, Result);
          else
            Str(Extended(Aligned(Value)):0:Digits, Result);
        end;
        Negative:=Result[1] = '-';
        if Negative then
          System.Delete(Result, 1, 1);
        P := Pos('.', Result);
        If P <> 0 Then Result[P] := DS else P := Length(Result)+1;
        Dec(P, 3);
        While (P > 1) Do
        Begin
          If FormatSettings.ThousandSeparator<>#0 Then
            Insert(FormatSettings.ThousandSeparator, Result, P);
          Dec(P, 3);
        End;

        if (length(Result) > 1) and Negative then
          Negative := not RemoveLeadingNegativeSign(Result);

        If Not Negative Then
        Begin
          Case FormatSettings.CurrencyFormat Of
            0: Result := FormatSettings.CurrencyString + Result;
            1: Result := Result + FormatSettings.CurrencyString;
            2: Result := FormatSettings.CurrencyString + ' ' + Result;
            3: Result := Result + ' ' + FormatSettings.CurrencyString;
          End
        End
        Else
        Begin
          Case FormatSettings.NegCurrFormat Of
            0: Result := '(' + FormatSettings.CurrencyString + Result + ')';
            1: Result := '-' + FormatSettings.CurrencyString + Result;
            2: Result := FormatSettings.CurrencyString + '-' + Result;
            3: Result := FormatSettings.CurrencyString + Result + '-';
            4: Result := '(' + Result + FormatSettings.CurrencyString + ')';
            5: Result := '-' + Result + FormatSettings.CurrencyString;
            6: Result := Result + '-' + FormatSettings.CurrencyString;
            7: Result := Result + FormatSettings.CurrencyString + '-';
            8: Result := '-' + Result + ' ' + FormatSettings.CurrencyString;
            9: Result := '-' + FormatSettings.CurrencyString + ' ' + Result;
            10: Result := Result + ' ' + FormatSettings.CurrencyString + '-';
            11: Result := FormatSettings.CurrencyString + ' ' + Result + '-';
            12: Result := FormatSettings.CurrencyString + ' ' + '-' + Result;
            13: Result := Result + '-' + ' ' + FormatSettings.CurrencyString;
            14: Result := '(' + FormatSettings.CurrencyString + ' ' + Result + ')';
            15: Result := '(' + Result + ' ' + FormatSettings.CurrencyString + ')';
          End;
        End;
      End;
  End;
  if not (format in [ffCurrency]) and (length(Result) > 1) and (Result[1] = '-') then
    RemoveLeadingNegativeSign(Result);
End;
{$macro off}

{$ifdef FPC_HAS_TYPE_EXTENDED}
Function FloatToStr(Value: Extended; Const FormatSettings: TFormatSettings): String;
Begin
  Result := FloatToStrFIntl(Value, ffGeneral, 15, 0, fvExtended,FormatSettings);
End;


Function FloatToStr(Value: Extended): String;

begin
  Result:=FloatToStr(Value,DefaultFormatSettings);
end;
{$endif FPC_HAS_TYPE_EXTENDED}


Function FloatToStr(Value: Currency; Const FormatSettings: TFormatSettings): String;
Begin
  Result := FloatToStrFIntl(Value, ffGeneral, 15, 0, fvCurrency,FormatSettings);
End;


Function FloatToStr(Value: Currency): String;

begin
  Result:=FloatToStr(Value,DefaultFormatSettings);
end;


Function FloatToStr(Value: Double; Const FormatSettings: TFormatSettings): String;
var
  e: Extended;
Begin
  e := Value;
  Result := FloatToStrFIntl(e, ffGeneral, 15, 0, fvDouble,FormatSettings);
End;


Function FloatToStr(Value: Double): String;

begin
  Result:=FloatToStr(Value,DefaultFormatSettings);
end;


Function FloatToStr(Value: Single; Const FormatSettings: TFormatSettings): String;
var
  e: Extended;
Begin
  e := Value;
  Result := FloatToStrFIntl(e, ffGeneral, 15, 0, fvSingle,FormatSettings);
End;


Function FloatToStr(Value: Single): String;

begin
  Result:=FloatToStr(Value,DefaultFormatSettings);
end;


Function FloatToStr(Value: Comp; Const FormatSettings: TFormatSettings): String;
var
  e: Extended;
Begin
  e := Value;
  Result := FloatToStrFIntl(e, ffGeneral, 15, 0, fvComp,FormatSettings);
End;


Function FloatToStr(Value: Comp): String;

begin
  Result:=FloatToStr(Value,DefaultFormatSettings);
end;

{$ifndef FPC_COMP_IS_INT64}
Function FloatToStr(Value: Int64): String;

begin
  Result:=FloatToStr(Value,DefaultFormatSettings);
end;

Function FloatToStr(Value: Int64; Const FormatSettings: TFormatSettings): String;

var
  e: Extended;

Begin
  e := Comp(Value);
  Result := FloatToStrFIntl(e, ffGeneral, 15, 0, fvComp,FormatSettings);
End;
{$endif FPC_COMP_IS_INT64}


Function FloatToText(Buffer: PAnsiChar; Value: Extended; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): Longint;
Var
  Tmp: String[40];
Begin
  Tmp := FloatToStrF(Value, format, Precision, Digits,FormatSettings);
  Result := Length(Tmp);
  Move(Tmp[1], Buffer[0], Result);
End;

Function FloatToText(Buffer: PWideChar; Value: Extended; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): Longint;
Var
  Tmp: UnicodeString;
Begin
  Tmp := FloatToStrF(Value, format, Precision, Digits,FormatSettings);
  Result := Length(Tmp);
  Move(Tmp[1], Buffer[0], Result*SizeOf(WideChar));
End;


Function FloatToText(Buffer: PAnsiChar; Value: Extended; format: TFloatFormat; Precision, Digits: Integer): Longint;

begin
  Result:=FloatToText(Buffer,Value,Format,Precision,Digits,DefaultFormatSettings);
end;

Function FloatToText(Buffer: PWideChar; Value: Extended; format: TFloatFormat; Precision, Digits: Integer): Longint;

begin
  Result:=FloatToText(Buffer,Value,Format,Precision,Digits,DefaultFormatSettings);
end;



{$ifdef FPC_HAS_TYPE_EXTENDED}
Function FloatToStrF(Value: Extended; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): String;
begin
  Result := FloatToStrFIntl(value,format,precision,digits,fvExtended,FormatSettings);
end;


Function FloatToStrF(Value: Extended; format: TFloatFormat; Precision, Digits: Integer): String;

begin
  Result:=FloatToStrF(Value,Format,Precision,Digits,DefaultFormatSettings);
end;
{$endif}


Function FloatToStrF(Value: Currency; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): String;
begin
  Result := FloatToStrFIntl(value,format,precision,digits,fvCurrency,FormatSettings);
end;


Function FloatToStrF(Value: Currency; format: TFloatFormat; Precision, Digits: Integer): String;

begin
  Result:=FloatToStrF(Value,format,Precision,Digits,DefaultFormatSettings);
end;


Function FloatToStrF(Value: Double; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): String;
var
  e: Extended;
begin
  e := Value;
  result := FloatToStrFIntl(e,format,precision,digits,fvDouble,FormatSettings);
end;


Function FloatToStrF(Value: Double; format: TFloatFormat; Precision, Digits: Integer): String;

begin
  Result:= FloatToStrF(Value,Format,Precision,Digits,DefaultFormatSettings);
end;


Function FloatToStrF(Value: Single; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): String;

var
  e: Extended;
begin
  e:=Value;
  result := FloatToStrFIntl(e,format,precision,digits,fvSingle,FormatSettings);
end;


Function FloatToStrF(Value: Single; format: TFloatFormat; Precision, Digits: Integer): String;

begin
  Result:= FloatToStrF(Value,Format,Precision,Digits,DefaultFormatSettings);
end;


Function FloatToStrF(Value: Comp; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): String;

var
  e: Extended;
begin
  e := Value;
  Result := FloatToStrFIntl(e,format,precision,digits,fvComp,FormatSettings);
end;


Function FloatToStrF(Value: Comp; format: TFloatFormat; Precision, Digits: Integer): String;

begin
  Result:=FloatToStrF(Value,Format,Precision,Digits,DefaultFormatSettings);
end;



{$ifndef FPC_COMP_IS_INT64}
Function FloatToStrF(Value: Int64; format: TFloatFormat; Precision, Digits: Integer; Const FormatSettings: TFormatSettings): String;

var
  e: Extended;
begin
  e := Comp(Value);
  result := FloatToStrFIntl(e,format,precision,digits,fvComp,FormatSettings);
end;


Function FloatToStrF(Value: Int64; format: TFloatFormat; Precision, Digits: Integer): String;

begin
  Result:=FloatToStrF(Value,Format,Precision,Digits,DefaultFormatSettings);
end;
{$endif FPC_COMP_IS_INT64}


Function CurrToStrF(Value: Currency; Format: TFloatFormat; Digits: Integer; Const FormatSettings: TFormatSettings): string;

begin
  result:=FloatToStrF(Value,Format,19,Digits,FormatSettings);
end;


Function CurrToStrF(Value: Currency; Format: TFloatFormat; Digits: Integer): string;

begin
  Result:=CurrToStrF(Value,Format,Digits,DefaultFormatSettings);
end;


Function FloatToDateTime (Const Value : Extended) : TDateTime;
begin
  If (Value<MinDateTime) or (Value>MaxDateTime) then
    Raise EConvertError.CreateFmt (SInvalidDateTimeFloat,[Value]);
  Result:=Value;
end;

function TryFloatToCurr(const Value: Extended; var AResult: Currency): Boolean;

begin
  Result:=(Value>=MinCurrency) and (Value<=MaxCurrency);
  if Result then
    AResult := Value;
end;

function FloatToCurr(const Value: Extended): Currency;

begin
  if not TryFloatToCurr(Value, Result) then
    Raise EConvertError.CreateFmt(SInvalidCurrency, [FloatToStr(Value)]);
end;


Function CurrToStr(Value: Currency): string;
begin
  Result:=FloatToStrF(Value,ffGeneral,-1,0);
end;


Function CurrToStr(Value: Currency; Const FormatSettings: TFormatSettings): string;
begin
  Result:=FloatToStrF(Value,ffGeneral,-1,0,FormatSettings);
end;


function StrToCurr(const S: string): Currency;
begin
  if not InternalTextToFloat(S, Result, fvCurrency, DefaultFormatSettings) then
    Raise EConvertError.createfmt(SInValidFLoat,[S]);
end;


function StrToCurr(const S: string; Const FormatSettings: TFormatSettings): Currency;
begin
  if not InternalTextToFloat(S, Result, fvCurrency,FormatSettings) then
    Raise EConvertError.createfmt(SInValidFLoat,[S]);
end;


Function TryStrToCurr(Const S : String; Out Value: Currency): Boolean;
Begin
  Result := InternalTextToFloat(S, Value, fvCurrency, DefaultFormatSettings);
End;


function TryStrToCurr(const S: string;Out Value : Currency; Const FormatSettings: TFormatSettings): Boolean;
Begin
  Result := InternalTextToFloat(S, Value, fvCurrency,FormatSettings);
End;


function StrToCurrDef(const S: string; Default : Currency): Currency;
begin
  if not InternalTextToFloat(S, Result, fvCurrency, DefaultFormatSettings) then
    Result:=Default;
end;

function StrToCurrDef(const S: string; Default : Currency; Const FormatSettings: TFormatSettings): Currency;
begin
  if not InternalTextToFloat(S, Result, fvCurrency,FormatSettings) then
    Result:=Default;
end;
{$endif FPUNONE}

function AnsiDequotedStr(const S: string; AQuote: Char): string;

var p : PChar;

begin
  p:=PChar(pointer(s)); // work around CONST. Ansiextract is safe for nil
  result:=AnsiExtractquotedStr(p,AQuote);
end;

function StrToBool(const S: string): Boolean;
begin
  if not(TryStrToBool(S,Result,DefaultFormatSettings)) then
    Raise EConvertError.CreateFmt(SInvalidBoolean,[S]);
end;

function StrToBool(const S: string; const FormatSettings: TFormatSettings): Boolean;
begin
  if not(TryStrToBool(S,Result,FormatSettings)) then
    Raise EConvertError.CreateFmt(SInvalidBoolean,[S]);
end;

{ The first publisher transfers its managed value. Other callers retain
  their private copies, which are finalized when they return. }
procedure PublishIfEmpty(var Dest, Candidate: Pointer);
begin
{$ifdef FPC_HAS_FEATURE_THREADING}
  if InterlockedCompareExchange(Dest,Candidate,nil)<>nil then
    exit;
{$else}
  Dest:=Candidate;
{$endif}
  Candidate:=nil;
end;

procedure PublishBoolStr(var Dest: Pointer; const Value: string);
var
  Words: array of string;
begin
  SetLength(Words,1);
  Words[0]:=Value;
  PublishIfEmpty(Dest,Pointer(Words));
end;

procedure CheckBoolStrs;
begin
  { Applications can supply their own words before the first conversion. }
  if TrueBoolStrs=nil then
    PublishBoolStr(Pointer(TrueBoolStrs),'True');
  if FalseBoolStrs=nil then
    PublishBoolStr(Pointer(FalseBoolStrs),'False');
end;

function BoolToStr(B: Boolean;UseBoolStrs:Boolean=False): string;
begin
 if UseBoolStrs Then
  begin
    CheckBoolStrs;
    if B then
      Result:=TrueBoolStrs[0]
    else
      Result:=FalseBoolStrs[0];
  end
 else
  If B then
    Result:='-1'
  else
    Result:='0';
end;

// from textmode IDE util funcs.
function BoolToStr(B: boolean; const TrueS, FalseS: string): string;
begin
  if B then Result:=TrueS else BoolToStr:=FalseS;
end;

function StrToBoolDef(const S: string; Default: Boolean): Boolean;
begin
  if not(TryStrToBool(S,Result)) then
    Result:=Default;
end;

function StrToBoolDef(const S: string; Default: Boolean; const FormatSettings: TFormatSettings): Boolean;
begin
  if not(TryStrToBool(S,Result,FormatSettings)) then
    Result:=Default;
end;

function TryStrToBool(const S: string; out Value: Boolean): Boolean;

begin
  Result:=TryStrToBool(S,Value,DefaultFormatSettings);
end;

function TryStrToBool(const S: string; out Value: Boolean; const FormatSettings: TFormatSettings): Boolean;
Var
  Temp : String;
  I    : Longint;
{$ifdef FPUNONE}
  D : Longint;
{$else}
  D : Double;
{$endif}
  Code: word;
begin
  Temp:=upcase(S);
  Val(temp,D,code);
  Result:=true;
  If (Code=0) or TryStrToFloat(S,D,FormatSettings) then
{$ifdef FPUNONE}
    Value:=(D<>0)
{$else}
    Value:=(D<>0.0)
{$endif}
  else
    begin
      CheckBoolStrs;
      for I:=low(TrueBoolStrs) to High(TrueBoolStrs) do
        if Temp=upcase(TrueBoolStrs[I]) then
          begin
            Value:=true;
            exit;
          end;
      for I:=low(FalseBoolStrs) to High(FalseBoolStrs) do
        if Temp=upcase(FalseBoolStrs[I]) then
          begin
            Value:=false;
            exit;
          end;
      Result:=false;
    end;
end;

{$ifndef FPUNONE}

Function FloatToTextFmt(Buffer: PChar; Value: Extended; format: PChar): Integer;

begin
  Result:=FloatToTextFmt(Buffer,Value,Format,DefaultFormatSettings);
end;

{$MACRO ON}
{$define FPChar:=PAnsiChar}
{$define FChar:=AnsiChar}
{$define FString:=AnsiString}

{$I fmtflt.inc}
{$undef FPChar}
{$undef FChar}
{$undef FString}

{$MACRO ON}
{$define FPChar:=PWideChar}
{$define FChar:=WideChar}
{$define FString:=UnicodeString}

{$I fmtflt.inc}
{$define FPChar:=PAnsiChar}
{$define FChar:=AnsiChar}
{$define FString:=AnsiString}


Function FloatToTextFmt(Buffer: PChar; Value: Extended; format: PChar; const FormatSettings : TFormatSettings): Integer;

begin
  Result:=IntFloatToTextFmt(Buffer,Value,fvExtended,Format,FormatSettings);
end;

Procedure FloatToDecimal(Out Result: TFloatRec; const Value; ValueType: TFloatValue; Precision, Decimals : integer);
var
  Buffer: String[254];  //Though str func returns only 25 chars, this might change in the future
  InfNan: string[3];
  N, L, Start, C, ExpIdx, ExponentSign: Integer;
  GotNonZeroBeforeDot, BeforeDot : boolean;
{$ifndef FPC_HAS_TYPE_EXTENDED}
  FloatDigits: TSysFloatDigits;
  DigitCount, Exponent10, FloatClass: Integer;
  IsNegative: Boolean;
{$endif FPC_HAS_TYPE_EXTENDED}

begin
{$ifndef FPC_HAS_TYPE_EXTENDED}
  if ValueType in [fvExtended, fvDouble, fvReal] then
    begin
      { The digit sequence comes straight from the Grisu core: the same
        digits Str would print, without rendering and re-parsing text.
        This direct path is used where Extended aliases Double.  A target
        with a distinct 80-bit Extended keeps the correctly typed text path
        below: its native core has a different rounding boundary, and it
        cannot accept Double storage without reinterpreting adjacent bytes.
        fvSingle stays on the text path below: its historical contract is
        the 10-digit Str form rounded once more by the tail here, which a
        direct 9-digit conversion would change. }
      SysFloatDigits(Extended(Value), 17, FloatDigits, DigitCount,
        Exponent10, IsNegative, FloatClass);
      Result.Negative := IsNegative;
      If FloatClass <> 0 then
        begin
          Result.Digits[0] := #0;
          If FloatClass = 1 then
            Result.Exponent := 32767
          else
            begin
              { Str renders NaN without a sign, keep that contract }
              Result.Negative := False;
              Result.Exponent := -32768;
            end;
          exit;
        end;
      Result.Exponent := Exponent10;
      for N := 0 to DigitCount - 1 do
        Result.Digits[N] := AnsiChar(FloatDigits[N] + Ord('0'));
      N := DigitCount;
      GotNonZeroBeforeDot := DigitCount > 0;
    end
  else
{$endif FPC_HAS_TYPE_EXTENDED}
    begin
  case ValueType of
    fvExtended:
      Str(Extended(Value):25, Buffer);
    fvDouble,
    fvReal:
      Str(Double(Value):25, Buffer);
    fvSingle:
      Str(Single(Value):16, Buffer);
    fvCurrency:
      Str(Currency(Value):25, Buffer);
    fvComp:
      Str(Currency(Value):23, Buffer);
  end;

  N := 1;
  L := Byte(Buffer[0]);
  while Buffer[N]=' ' do
    Inc(N);
  Result.Negative := (Buffer[N] = '-');
  if Result.Negative then
    Inc(N)
  else if (Buffer[N] = '+') then
    inc(N);
  { special cases for Inf and Nan }
  if (L>=N+2) then
    begin
      InfNan:=copy(Buffer,N,3);
      if (InfNan='Inf') then
        begin
          Result.Digits[0]:=#0;
          Result.Exponent:=32767;
          exit
        end;
      if (InfNan='Nan') then
        begin
          Result.Digits[0]:=#0;
          Result.Exponent:=-32768;
          exit
        end;
    end;
  Start := N;  //Start of digits
  Result.Exponent := 0; BeforeDot := true;
  GotNonZeroBeforeDot := false;
  while (L>=N) and (Buffer[N]<>'E') do
    begin
      if Buffer[N]='.' then
        BeforeDot := false
      else
        begin
          if BeforeDot then
            begin  // Currently this is always 1 AnsiChar
              Inc(Result.Exponent);
              Result.Digits[N-Start] := Buffer[N];
              if Buffer[N] <> '0' then
                GotNonZeroBeforeDot := true;
            end
          else
            Result.Digits[N-Start-1] := Buffer[N]
        end;
      Inc(N);
    end;
  Inc(N); // Pass through 'E'
  if N<=L then
    begin
      // Scan with a dedicated index: N must stay just past 'E', the digit
      // count below is computed from it.
      ExpIdx := N;
      ExponentSign := 1;
      if Buffer[ExpIdx] = '-' then
        begin
          ExponentSign := -1;
          Inc(ExpIdx);
        end
      else if Buffer[ExpIdx] = '+' then
        Inc(ExpIdx);
      C := 0;
      while (ExpIdx <= L) and (Buffer[ExpIdx] in ['0'..'9']) do
        begin
          C := C * 10 + Ord(Buffer[ExpIdx]) - Ord('0');
          Inc(ExpIdx);
        end;
      Inc(Result.Exponent, ExponentSign * C);
    end;
  // Calculate number of digits we have from str
  if BeforeDot then
    N := N - Start - 1
  else
    N := N - Start - 2;
    end;
  L := SizeOf(Result.Digits);
  if N<L then
    FillChar(Result.Digits[N], L-N, '0');  //Zero remaining space
  if Decimals + Result.Exponent < Precision Then //After this it is the same as in FloatToDecimal
    N := Decimals + Result.Exponent
  Else
    N := Precision;
  if N >= L Then
    N := L-1;
  if N = 0 Then
    begin
      if Result.Digits[0] >= '5' Then
        begin
          Result.Digits[0] := '1';
          Result.Digits[1] := #0;
          Inc(Result.Exponent);
        end
      Else
        Result.Digits[0] := #0;
    end  //N=0
  Else if N > 0 Then
    begin
      if Result.Digits[N] >= '5' Then
        begin
          Repeat
            Result.Digits[N] := #0;
            Dec(N);
            Inc(Result.Digits[N]);
          Until (N = 0) Or (Result.Digits[N] < ':');
          If Result.Digits[0] = ':' Then
            begin
              Result.Digits[0] := '1';
              Inc(Result.Exponent);
            end;
        end
      Else
        begin
          Result.Digits[N] := '0';
          While (N > -1) And (Result.Digits[N] = '0') Do
            begin
              Result.Digits[N] := #0;
              Dec(N);
            end;
        end;
      end //N>0
  Else
    Result.Digits[0] := #0;
  if (Result.Digits[0] = #0) and
     not GotNonZeroBeforeDot then
    begin
      Result.Exponent := 0;
      Result.Negative := False;
    end;
end;


Procedure FloatToDecimal(Out Result: TFloatRec; Value: Extended; Precision, Decimals : integer);

begin
  FloatToDecimal(Result,Value,fvExtended,Precision,Decimals);
end;

Function FormatFloat(Const Format : String; Value : Extended; Const FormatSettings: TFormatSettings) : String;

Var
  buf : Array[0..1024] of Char;
  Len: Integer;

Begin
  Len:=FloatToTextFmt(PChar(@Buf[0]),Value,PChar(Format),FormatSettings);
  Buf[Len]:=#0;
  Result:=StrPas(Pchar(@Buf[0]));
End;

Function FormatFloat(Const format: String; Value: Extended): String;

begin
  Result:=FormatFloat(Format,Value,DefaultFormatSettings);
end;

Function FormatCurr(const Format: string; Value: Currency; Const FormatSettings: TFormatSettings): string;
begin
  Result := FormatFloat(Format, Value,FormatSettings);
end;

function FormatCurr(const Format: string; Value: Currency): string;

begin
  Result:=FormatCurr(Format,Value,DefaultFormatSettings);
end;

{$endif}

{==============================================================================}
{   extra functions                                                            }
{==============================================================================}

{   LeftStr returns Count left-most characters from S }

function LeftStr(const S: string; Count: integer): string;
begin
  result := Copy(S, 1, Count);
end ;

{ RightStr returns Count right-most characters from S }

function RightStr(const S: string; Count: integer): string;
begin
   If Count>Length(S) then
     Count:=Length(S);
   result := Copy(S, 1 + Length(S) - Count, Count);
end;

{    BCDToInt converts the BCD value Value to an integer   }

function BCDToInt(Value: integer): integer;
var i, j, digit: integer;
begin
result := 0;
j := 1;

for i := 0 to SizeOf(Value) shl 1 - 1 do begin
   digit := Value and 15;

   if digit > $9 then
   begin
       if i = 0 then
       begin
           if digit in [$B, $D] then j := -1
       end
       else raise EConvertError.createfmt(SInvalidBCD,[Value]);
   end
   else
   begin
      result := result + j * digit;
      j := j * 10;
      end ;
   Value := Value shr 4;
   end ;
end ;

Function LastDelimiter(const Delimiters, S: string): SizeInt;
var
  chs: TSysCharSet;
  I: SizeInt;

begin
  chs := [];
  for I := 1 to Length(Delimiters) do
    Include(chs, Delimiters[I]);
  Result:=Length(S);
  While (Result>0) and not (S[Result] in chs) do
    Dec(Result);
end;

{$macro on}
{$define INSTRINGREPLACE}
{$define SRString:=AnsiString}
{$define SRUpperCase:=AnsiUppercase}
{$define SRPCHAR:=PAnsiChar}
{$define SRCHAR:=AnsiChar}
{$define SRINDEXCHAR:=IndexByte}
{$define SRCOMPARECHAR:=CompareByte}

Function StringReplace(const S, OldPattern, NewPattern: Ansistring;  Flags: TReplaceFlags): Ansistring;

Var
  C : Integer;

begin
  Result:=StringReplace(S,OldPattern,NewPattern,Flags,C);
end;

function StringReplace(const S, OldPattern, NewPattern: Ansistring;  Flags: TReplaceFlags; Out aCount : Integer): Ansistring;

{$i syssr.inc}

{$undef INSTRINGREPLACE}
{$undef SRString}
{$undef SRUpperCase}
{$undef SRPCHAR}
{$undef SRCHAR}
{$undef SRINDEXCHAR}
{$undef SRCOMPARECHAR}

Function IsDelimiter(const Delimiters, S: string; Index: SizeInt): Boolean;

begin
  Result:=False;
  If (Index>0) and (Index<=Length(S)) then
    Result:=Pos(S[Index],Delimiters)<>0; // Note we don't do MBCS yet
end;

Function ByteToCharLen(const S: string; MaxLen: SizeInt): SizeInt;

begin
  Result:=Length(S);
  If Result>MaxLen then
    Result:=MaxLen;
end;

Function ByteToCharIndex(const S: string; Index: SizeInt): SizeInt;

begin
  Result:=Index;
end;


Function CharToByteLen(const S: string; MaxLen: SizeInt): SizeInt;

begin
  Result:=Length(S);
  If Result>MaxLen then
    Result:=MaxLen;
end;

Function CharToByteIndex(const S: string; Index: SizeInt): SizeInt;

begin
  Result:=Index;
end;

Function ByteType(const S: string; Index: SizeUInt): TMbcsByteType;

begin
  Result:=mbSingleByte;
end;


Function StrByteType(Str: PAnsiChar; Index: SizeUInt): TMbcsByteType;
begin
  Result:=mbSingleByte;
end;


Function StrCharLength(const Str: PAnsiChar): SizeInt;
begin
  result:=widestringmanager.CharLengthPCharProc(Str);
end;


function StrNextChar(const Str: PAnsiChar): PAnsiChar;
begin
  result:=Str+StrCharLength(Str);
end;



function FindCmdLineSwitch(const Switch: string; var Value: string; IgnoreCase: Boolean = True; const SwitchTypes: TCmdLineSwitchTypes = [clstValueNextParam, clstValueAppended]): Boolean;

const
{$IFDEF WINDOWS}
  SwitchChars = ['-','/'];
{$ELSE}
  SwitchChars = ['-'];
{$ENDIF}

Var
  I,L,SL : Integer;
  S,T,R : String;

begin
  Result:=False;
  S:=Switch;
  If IgnoreCase then
    S:=UpperCase(S);
  SL:=Length(S);
  I:=ParamCount;
  While (Not Result) and (I>0) do
    begin
    L:=Length(Paramstr(I));
    If (L>0) and (ParamStr(I)[1] in SwitchChars) then
      begin
      T:=Copy(ParamStr(I),2,SL);
      If IgnoreCase then
        T:=UpperCase(T);
      R:=Copy(ParamStr(I),2+SL);
      Result:=(S=T);
      end;
    If Result then
      begin
      if clstValueAppended in SwitchTypes then
        begin
        if (R<>'') and (R[1]=':') then
          Delete(R,1,1);
        Value:=R;
        end;
      if (R='') and (clstValueNextParam in SwitchTypes) then
        begin
        if (I<ParamCount) then
          Value:=Paramstr(I+1);
        end;
      end;
    Dec(i);
    end;
end;

Function FindCmdLineSwitch(const Switch: string; const Chars: TSysCharSet;IgnoreCase: Boolean): Boolean;

Var
  I,L : Integer;
  S,T : String;

begin
  Result:=False;
  S:=Switch;
  If IgnoreCase then
    S:=UpperCase(S);
  I:=ParamCount;
  While (Not Result) and (I>0) do
    begin
    L:=Length(Paramstr(I));
    If (L>0) and (ParamStr(I)[1] in Chars) then
      begin
      T:=Copy(ParamStr(I),2,L-1);
      If IgnoreCase then
        T:=UpperCase(T);
      Result:=S=T;
      end;
    Dec(i);
    end;
end;

Function FindCmdLineSwitch(const Switch: string; IgnoreCase: Boolean): Boolean;

begin
  Result:=FindCmdLineSwitch(Switch,SwitchChars,IgnoreCase);
end;

Function FindCmdLineSwitch(const Switch: string): Boolean;

begin
  Result:=FindCmdLineSwitch(Switch,SwitchChars,False);
end;

function WrapText(const Line, BreakStr: string; const BreakChars: TSysCharSet;  MaxCol: Integer): string;

const
  Quotes = ['''', '"'];

Var
  L : String;
  C,LQ,BC : AnsiChar;
  P,BLen,Len : Integer;
  HB,IBC : Boolean;

begin
  Result:='';
  L:=Line;
  Blen:=Length(BreakStr);
  If (BLen>0) then
    BC:=BreakStr[1]
  else
    BC:=#0;
  Len:=Length(L);
  While (Len>0) do
    begin
    P:=1;
    LQ:=#0;
    HB:=False;
    IBC:=False;
    While ((P<=Len) and ((P<=MaxCol) or not IBC)) and ((LQ<>#0) or Not HB) do
      begin
      C:=L[P];
      If (C=LQ) then
        LQ:=#0
      else If (C in Quotes) then
        LQ:=C;
      If (LQ<>#0) then
        Inc(P)
      else
        begin
        HB:=((C=BC) and (BreakStr=Copy(L,P,BLen)));
        If HB then
          Inc(P,Blen)
        else
          begin
          If (P>=MaxCol) then
            IBC:=C in BreakChars;
          Inc(P);
          end;
        end;
//      Writeln('"',C,'" : IBC : ',IBC,' HB  : ',HB,' LQ  : ',LQ,' P>MaxCol : ',P>MaxCol);
      end;
    Result:=Result+Copy(L,1,P-1);
    Delete(L,1,P-1);
    Len:=Length(L);
    If (Len>0) and Not HB then
      Result:=Result+BreakStr;
    end;
end;

function WrapText(const Line: string; MaxCol: Integer): string;
begin
  Result:=WrapText(Line,sLineBreak, [' ', '-', #9], MaxCol);
end;


{$ifndef FPC_NOGENERICANSIROUTINES}
{
   Case Translation Tables
   Can be used in internationalization support.

   Although these tables can be obtained through system calls
cd    it is better to not use those, since most implementation are not 100%
   WARNING:
   before modifying a translation table make sure that the current codepage
   of the OS corresponds to the one you make changes to
}



const
{$if defined(MSDOS) or defined(GO32V2) or defined(WATCOM) or defined(WIN16) }
   { upper case translation table for character set 850 }
   CP850UCT: array[128..255] of AnsiChar =
   (#128,#154,#144,#182,#142,#182,#143,#128,#210,#211,#212,#216,#215,#222,#142,#143,
    #144,#146,#146,#226,#153,#227,#234,#235,'Y',#153,#154,#157,#156,#157,#158,#159,
    #181,#214,#224,#233,#165,#165,#166,#167,#168,#169,#170,#171,#172,#173,#174,#175,
    #176,#177,#178,#179,#180,#181,#182,#183,#184,#185,#186,#187,#188,#189,#190,#191,
    #192,#193,#194,#195,#196,#197,#199,#199,#200,#201,#202,#203,#204,#205,#206,#207,
    #208,#209,#210,#211,#212,#213,#214,#215,#216,#217,#218,#219,#220,#221,#222,#223,
    #224,#225,#226,#227,#229,#229,#230,#237,#232,#233,#234,#235,#237,#237,#238,#239,
    #240,#241,#242,#243,#244,#245,#246,#247,#248,#249,#250,#251,#252,#253,#254,#255);

   { lower case translation table for character set 850 }
   CP850LCT: array[128..255] of AnsiChar =
   (#135,#129,#130,#131,#132,#133,#134,#135,#136,#137,#138,#139,#140,#141,#132,#134,
    #130,#145,#145,#147,#148,#149,#150,#151,#152,#148,#129,#155,#156,#155,#158,#159,
    #160,#161,#162,#163,#164,#164,#166,#167,#168,#169,#170,#171,#172,#173,#174,#175,
    #176,#177,#178,#179,#180,#160,#131,#133,#184,#185,#186,#187,#188,#189,#190,#191,
    #192,#193,#194,#195,#196,#197,#198,#198,#200,#201,#202,#203,#204,#205,#206,#207,
    #208,#209,#136,#137,#138,#213,#161,#140,#139,#217,#218,#219,#220,#221,#141,#223,
    #162,#225,#147,#149,#228,#228,#230,#237,#232,#163,#150,#151,#236,#236,#238,#239,
    #240,#241,#242,#243,#244,#245,#246,#247,#248,#249,#250,#251,#252,#253,#254,#255);
{$endif}

   { upper case translation table for character set ISO 8859/1  Latin 1  }
   CPISO88591UCT: array[192..255] of AnsiChar =
   ( #192, #193, #194, #195, #196, #197, #198, #199,
     #200, #201, #202, #203, #204, #205, #206, #207,
     #208, #209, #210, #211, #212, #213, #214, #215,
     #216, #217, #218, #219, #220, #221, #222, #223,
     #192, #193, #194, #195, #196, #197, #198, #199,
     #200, #201, #202, #203, #204, #205, #206, #207,
     #208, #209, #210, #211, #212, #213, #214, #247,
     #216, #217, #218, #219, #220, #221, #222, #89 );

   { lower case translation table for character set ISO 8859/1  Latin 1  }
   CPISO88591LCT: array[192..255] of AnsiChar =
   ( #224, #225, #226, #227, #228, #229, #230, #231,
     #232, #233, #234, #235, #236, #237, #238, #239,
     #240, #241, #242, #243, #244, #245, #246, #215,
     #248, #249, #250, #251, #252, #253, #254, #223,
     #224, #225, #226, #227, #228, #229, #230, #231,
     #232, #233, #234, #235, #236, #237, #238, #239,
     #240, #241, #242, #243, #244, #245, #246, #247,
     #248, #249, #250, #251, #252, #253, #254, #255 );

{$endif FPC_NOGENERICANSIROUTINES}

function sscanf(const s: string; const fmt : string;const Pointers : array of Pointer) : Integer;
  var
    i,j,n,m : SizeInt;
    s1      : string;

  function GetInt(unsigned : boolean=false) : Integer;
    begin
      s1 := '';
      while (Length(s) > n) and (s[n] = ' ') do
        inc(n);
      { read sign }
      if (Length(s)>= n) and (s[n] in ['+', '-']) then
        begin
          { don't accept - when reading unsigned }
          if unsigned and (s[n]='-') then
            begin
              result:=length(s1);
              exit;
            end
          else
            begin
              s1:=s1+s[n];
              inc(n);
            end;
        end;
      { read numbers }
      while (Length(s) >= n) and
            (s[n] in ['0'..'9']) do
        begin
          s1 := s1+s[n];
          inc(n);
        end;
      Result := Length(s1);
    end;


  function GetFloat : Integer;
    begin
      s1 := '';
      while (Length(s) > n) and (s[n] = ' ')  do
        inc(n);
      while (Length(s) >= n) and
            (((s[n] >= '0') and (s[n] <= '9')) or (s[n] = '+') or
             (s[n] = '-') or (s[n] = FormatSettings.DecimalSeparator) or
             (s[n] = 'e') or (s[n] = 'E')) do
        begin
          s1 := s1+s[n];
          inc(n);
        end;
      Result := Length(s1);
    end;


  function GetString : Integer;
    begin
      s1 := '';
      while (Length(s) > n) and (s[n] = ' ') do
        inc(n);
      while (Length(s) >= n) and (s[n] <> ' ')do
        begin
          s1 := s1+s[n];
          inc(n);
        end;
      Result := Length(s1);
    end;


  function ScanStr(c : AnsiChar) : Boolean;
    begin
      while (Length(s) > n) and (s[n] <> c) do
        inc(n);
      inc(n);
      If (n <= Length(s)) then
        Result := True
      else
        Result := False;
    end;


  function GetFmt : Integer;
    begin
      Result := -1;
      while true do
        begin

          while (Length(fmt) > m) and (fmt[m] = ' ') do
            inc(m);

          if (m >= Length(fmt)) then
            break;

          if (fmt[m] = '%') then
            begin
              inc(m);
              case fmt[m] of
                'd':
                  Result:=vtInteger;
{$ifndef FPUNONE}
                'f':
                  Result:=vtExtended;
{$endif}
                's':
                  Result:=vtString;
                'c':
                  Result:=vtChar;
                else
                  raise EFormatError.CreateFmt(SInvalidFormat,[fmt]);
              end;
              inc(m);
              break;
            end;

          if not(ScanStr(fmt[m])) then
            break;
          inc(m);
        end;
    end;


  begin
    n := 1;
    m := 1;
    Result := 0;

    for i:=0 to High(Pointers) do
      begin
        j := GetFmt;
        case j of
          vtInteger :
            begin
              if GetInt>0 then
                begin
                  pLongint(Pointers[i])^:=StrToInt(s1);
                  inc(Result);
                end
              else
                break;

            end;

          vtchar :
            begin
              if Length(s)>n then
                begin
                  PChar(Pointers[i])^:=s[n];
                  inc(n);
                  inc(Result);
                end
              else
                break;

            end;

{$ifndef FPUNONE}
          vtExtended :
            begin
              if GetFloat>0 then
                begin
                  pextended(Pointers[i])^:=StrToFloat(s1);
                  inc(Result);
                end
              else
                break;
            end;
{$endif}

          vtString :
            begin
              if GetString > 0 then
                begin
                  pstring(Pointers[i])^:=s1;
                  inc(Result);
                end
              else
                break;
            end;
          else
            break;
        end;
      end;
   end;

{$macro on}
// Ansi version declaration
{$UNDEF SBUNICODE}
{$define SBChar:=AnsiChar}
{$define SBString:=AnsiString}
{$define TSBCharArray:=Array of SBChar}
{$define PSBChar:=PAnsiChar}
{$define SBRAWString:=RawByteString}
{$define TGenericStringBuilder:=TAnsiStringBuilder}

{$i syssb.inc}
{$undef SBChar}
{$undef SBString}
{$undef TSBCharArray}
{$undef PSBChar}
{$undef SBRAWString}
{$undef TGenericStringBuilder}

// Unicode version declaration

{$define SBUNICODE}
{$define SBChar:=WideChar}
{$define SBString:=UnicodeString}
{$define TSBCharArray:=Array of SBChar}
{$define PSBChar:=PWideChar}
{$define SBRAWString:=UnicodeString}
{$define TGenericStringBuilder:=TUnicodeStringBuilder}
{$i syssb.inc}
{$undef SBChar}
{$undef SBString}
{$undef TSBCharArray}
{$undef PSBChar}
{$undef SBRAWString}
{$undef TGenericStringBuilder}
{$undef SBUNICODE}

