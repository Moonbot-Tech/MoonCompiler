program sysutils_first_use_semantic;
{$mode delphi}{$H+}

uses
  {$ifdef UNIX}cthreads,{$endif} SysUtils, Classes;

const
  Readers = 12;
  Waves = 32;

type
  TReaderThread = class(TThread)
    FormatFirst: Boolean;
    procedure Execute; override;
  end;

var
  Ready, Wave: LongInt;
  Workers: array[1..Readers] of TReaderThread;
  {$ifdef UNIX}ExpectedDir: string;{$endif}

procedure Check(Ok: Boolean; const Detail: string);
begin
  if not Ok then
    raise Exception.Create(Detail);
end;

procedure Await(var Counter: LongInt; Target: LongInt);
var
  Started: QWord;
begin
  Started := GetTickCount64;
  while InterlockedCompareExchange(Counter, 0, 0) < Target do begin
    Check(GetTickCount64 - Started < 10000, 'reader deadline');
    Sleep(0);
  end;
end;

procedure TReaderThread.Execute;
var
  I: Integer;
  B: Boolean;
begin
  for I := 1 to Waves do begin
    InterlockedIncrement(Ready);
    Await(Wave, I);
    {$ifdef UNIX}
    if I = 1 then
      Check(GetUserDir = ExpectedDir, 'incomplete user directory');
    {$endif}
    if FormatFirst then begin
      Check(BoolToStr(True, True) = 'True', 'format true');
      Check(BoolToStr(False, True) = 'False', 'format false');
    end else begin
      Check(TryStrToBool('TrUe', B) and B, 'parse true');
      Check(not StrToBool('False', DefaultFormatSettings), 'parse false');
      Check(StrToBoolDef('True', False), 'default');
    end;
  end;
end;

procedure CheckReaders;
var
  I: Integer;
begin
  {$ifdef UNIX}
  ExpectedDir := GetEnvironmentVariable('HOME');
  if ExpectedDir = '' then
    ExpectedDir := GetTempDir(False)
  else
    ExpectedDir := IncludeTrailingPathDelimiter(ExpectedDir);
  {$endif}
  for I := 1 to Readers do begin
    Workers[I] := TReaderThread.Create(True);
    Workers[I].FormatFirst := Odd(I);
    Workers[I].Start;
  end;
  for I := 1 to Waves do begin
    { Ready means all readers finished the previous wave. Only the RTL
      may write the arrays while readers are running. }
    Await(Ready, Readers * I);
    TrueBoolStrs := nil;
    SetLength(FalseBoolStrs, 0);
    InterlockedExchange(Wave, I);
  end;
  for I := 1 to Readers do begin
    Workers[I].WaitFor;
    Check(Workers[I].FatalException = nil, 'concurrent reader failed');
    Workers[I].Free;
  end;
end;

var
  B: Boolean;
begin
  SetLength(TrueBoolStrs, Length(TrueBoolStrs)+1);
  TrueBoolStrs[High(TrueBoolStrs)] := 'Yes';
  Check(BoolToStr(True, True) = 'Yes', 'append before first conversion');
  CheckReaders;
  SetLength(TrueBoolStrs, 2);
  TrueBoolStrs[0] := 'Yes';
  TrueBoolStrs[1] := 'On';
  FalseBoolStrs := nil;
  Check(StrToBool('ON') and not StrToBool('False'), 'restore false only');
  Check(BoolToStr(True, True) = 'Yes', 'custom first choice');
  Check(not TryStrToBool('true', B), 'custom list replaces defaults');
  FalseBoolStrs[0] := 'No';
  TrueBoolStrs := nil;
  Check((BoolToStr(True, True) = 'True') and not StrToBool('NO'), 'restore true only');
  Check(StrToBool('-1') and not StrToBool('0'), 'numeric');
  WriteLn('SYSUTILS_FIRST_USE_PASS');
end.
