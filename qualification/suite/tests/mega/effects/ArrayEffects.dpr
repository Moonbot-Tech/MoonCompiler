program ArrayEffects;
{$mode delphiunicode}
uses SysUtils;

type
  TItem = record
    Value: Integer;
    CopyId: Integer;
    Name: UnicodeString;
    class operator Initialize(out D: TItem);
    class operator Assign(var D: TItem; const [ref] S: TItem);
    class operator Finalize(var D: TItem);
  end;
  TPair = array[2..3] of TItem;
  TWrap = record
    Tag: UnicodeString;
    Items: TPair;
  end;

var
  Src: array[1..3] of TItem;
  Pairs: array[0..1] of TPair;
  Wrapped: array[0..1] of TWrap;
  InitAt, AssignAt, FinalAt, Made, Calls, Cleaned, Entered, Runs, Errors: Integer;
  Active, StopInBody: Boolean;
  Live: array[1..64] of Boolean;

class operator TItem.Initialize(out D: TItem);
begin
  D.CopyId:=0;
  If not Active then Exit;
  If Made+1=InitAt then raise EAbort.Create('initialize');
  Inc(Made);
  If (Made>High(Live)) or Live[Made] then Halt(12);
  Live[Made]:=True;
  D.CopyId:=Made;
end;

class operator TItem.Assign(var D: TItem; const [ref] S: TItem);
begin
  Inc(Calls);
  D.Name:=S.Name;
  If Calls=AssignAt then raise EAbort.Create('assign');
  D.Value:=S.Value;
end;

class operator TItem.Finalize(var D: TItem);
begin
  If D.CopyId=0 then Exit;
  If (D.CopyId<1) or (D.CopyId>High(Live)) then Halt(12);
  If not Live[D.CopyId] then Halt(13);
  Live[D.CopyId]:=False;
  Inc(Cleaned);
  If Cleaned=FinalAt then raise EAbort.Create('finalize');
end;

procedure Touch(var X:TItem);
begin
  Inc(Entered);
  If (X.Value<>11) or (X.Name<>'a') or (X.CopyId=0) then Halt(14);
  If FinalAt=0 then X.Name:='b';
  X.Value:=22;
  If StopInBody then raise EAbort.Create('body');
end;

procedure One(X:array of TItem); noinline;
begin
  Touch(X[0]);
end;

procedure Three(X,Y,Z:array of TItem); cdecl; noinline;
begin
  Touch(Y[0]);
  If (X[0].Name<>'a') or (Z[0].Value<>11) then Halt(15);
end;

procedure Nest(X:array of TPair); noinline;
begin
  Touch(X[0][2]);
end;

procedure Mixed(X:array of TItem; A:TItem; Y:array of TPair); noinline;
begin
  Touch(X[0]);
  If (A.Value<>11) or (Y[0][2].Name<>'a') then Halt(16);
end;

procedure Container(X:array of TWrap); noinline;
begin
  Touch(X[0].Items[2]);
  If X[0].Tag<>'first' then Halt(17);
end;

procedure Invoke(Shape:Integer); noinline;
begin
  case Shape of
    0: One(Src);
    1: Three(Src,Src,Src);
    2: Nest(Pairs);
    3: Mixed(Src,Src[1],Pairs);
    4: Container(Wrapped);
  end;
end;

{ A callback can run without releasing either its own string or a sibling. }
procedure OwnStrings(var W:TWrap);
begin
  W.Tag:='first';
  W.Items[2].Name:='a';
  W.Items[3].Name:='a';
  UniqueString(W.Tag);
  UniqueString(W.Items[2].Name);
  UniqueString(W.Items[3].Name);
end;

function RetainedMask: Integer;
  function Bit(const S:UnicodeString; Value:Integer): Integer;
  begin
    case StringRefCount(S) of
      1: Result:=0;
      2: Result:=Value;
    else
      Halt(18);
    end;
  end;
var I:Integer;
begin
  Result:=0;
  for I:=0 to 1 do
    Result:=Result or ((Bit(Wrapped[I].Tag,1) or Bit(Wrapped[I].Items[2].Name,2) or
                       Bit(Wrapped[I].Items[3].Name,4)) shl (3*I));
end;

procedure Run(Shape,N,Stage,At:Integer);
const
  { In a failed pair the tag and the finalizing item's string survive.
    Throwing at the first element also skips the second item entirely. }
  Lost: array[1..4] of Integer = (7,5,56,40);
var
  Caught: UnicodeString;
  KnownLoss: Boolean;
  Retained: Integer;
begin
  Made:=0;
  Cleaned:=0;
  Calls:=0;
  Entered:=0;
  FillChar(Live,SizeOf(Live),0);
  InitAt:=0;
  AssignAt:=0;
  FinalAt:=0;
  StopInBody:=Stage=3;
  case Stage of
    1: InitAt:=At;
    2: AssignAt:=At;
    4: FinalAt:=At;
  end;
  Caught:='';
  If Shape=4 then begin
    OwnStrings(Wrapped[0]);
    OwnStrings(Wrapped[1]);
  end;
  Active:=True;
  try
    Invoke(Shape);
  except
    on E:EAbort do Caught:=E.Message;
  end;
  Active:=False;
  Inc(Runs);
  Retained:=0;
  If Shape=4 then Retained:=RetainedMask;
  KnownLoss:=(Shape=4) and (Stage=4) and (Made=4) and (Calls=4) and
             (Cleaned=4-Ord(Odd(At))) and (not Odd(At) or Live[At+1]) and
             (Retained=Lost[At]) and (ParamCount=0);
  If KnownLoss then WriteLn('KNOWN nested finalize ',At,' retained=',Retained);
  If (((Made<>Cleaned) or (Retained<>0)) and not KnownLoss) or (Entered<>Ord(not (Stage in [1,2]))) or
     ((Stage in [0,3,4]) and ((Made<>N) or (Calls<>N))) or
     ((Stage=0) and (Caught<>'')) or
     ((Stage=1) and (Caught<>'initialize')) or ((Stage=2) and (Caught<>'assign')) or
     ((Stage=3) and (Caught<>'body')) or ((Stage=4) and (Caught<>'finalize')) or
     (Src[1].Name<>'a') or (Pairs[0][2].Value<>11) or
     ((Shape=4) and (Wrapped[0].Items[2].Name<>'a')) then begin
    WriteLn('shape=',Shape,' stage=',Stage,' pos=',At,' made=',Made,' cleaned=',Cleaned,
            ' retained=',Retained,' calls=',Calls,' entered=',Entered,' caught=',Caught);
    Inc(Errors);
  end;
end;

const
  Counts: array[0..4] of Integer = (3,9,4,8,4);
var
  Shape, Stage, At, N: Integer;
begin
  Src[1].Name:='a';
  Src[1].Value:=11;
  Pairs[0][2].Name:='a';
  Pairs[0][2].Value:=11;
  Wrapped[0].Items[2].Value:=11;
  If (ParamCount=1) and (ParamStr(1)='nested-finalize') then begin
    for At:=1 to Counts[4] do Run(4,Counts[4],4,At);
    If Errors<>0 then Halt(1);
    WriteLn('NESTED_FINALIZE_PASS');
    Exit;
  end;
  for Shape:=0 to High(Counts) do begin
    N:=Counts[Shape];
    Run(Shape,N,0,0);
    Run(Shape,N,3,0);
    for Stage in [1,2,4] do
      for At:=1 to N do Run(Shape,N,Stage,At);
  end;
  If Errors<>0 then Halt(1);
  WriteLn('ARRAY_EFFECTS_PASS ',Runs);
end.
