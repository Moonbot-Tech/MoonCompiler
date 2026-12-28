program mixed_raising_finalize;
{$mode delphiunicode}
uses SysUtils;

type
  TItem = record
    Name: UnicodeString;
    class operator Assign(var Dest:TItem; const [ref] Source:TItem);
    class operator Finalize(var Dest:TItem);
  end;

var
  Item:TItem;
  Src,Replacement:UnicodeString;
  Active:Boolean;
  Freed:Integer;

class operator TItem.Assign(var Dest:TItem; const [ref] Source:TItem);
begin
  Dest.Name:=Source.Name;
end;

class operator TItem.Finalize(var Dest:TItem);
begin
  If Active then begin
    Inc(Freed);
    raise EAbort.Create('end');
  end;
end;

procedure Mixed(A:UnicodeString; B:TItem); inline;
begin
  A:=Replacement;
  If (A<>'value') or (B.Name<>'record') then Halt(2);
end;

procedure Plain(B:TItem; A:UnicodeString); noinline;
begin
  A:=Replacement;
  If (A<>'value') or (B.Name<>'record') then Halt(3);
end;

procedure Test(UseInline:Boolean);
var I:Integer;
begin
  Replacement:='value';
  UniqueString(Replacement);
  Freed:=0;
  Active:=True;
  for I:=1 to 3 do begin
    try
      If UseInline then Mixed(Src,Item) else Plain(Item,Src);
      Halt(4);
    except
      on E:EAbort do
        If (E.Message<>'end') or (Freed<>I) or
           (StringRefCount(Item.Name)<>1) or (StringRefCount(Src)<>1) then Halt(5);
    end;
    WriteLn('inline=',Ord(UseInline),' iteration=',I,' refs=',StringRefCount(Replacement));
  end;
  Active:=False;
end;

begin
  Src:='source';
  UniqueString(Src);
  Item.Name:='record';
  UniqueString(Item.Name);
  Test(False);
  Test(True);
end.
