program PlainParameter;
{$ifdef FPC}{$mode delphiunicode}{$else}{$APPTYPE CONSOLE}{$endif}
uses SysUtils;

type
  TPlain=record
    N:Integer;
    class operator Initialize(out V:TPlain);
    class operator Finalize(var V:TPlain);
  end;

var
  P:TPlain;
  Started,Finished,Entered:Integer;
  Active:Boolean;

class operator TPlain.Initialize(out V:TPlain);
begin
  If Active then begin
    Inc(Started);
    raise EAbort.Create('init');
  end;
  V.N:=0;
end;

class operator TPlain.Finalize(var V:TPlain);
begin
  If Active then Inc(Finished);
end;

procedure Take(A:TPlain); {$ifdef FPC}noinline;{$endif}
begin
  Inc(A.N);
  Inc(Entered,A.N);
end;

begin
  Active:=True;
  try
    Take(P);
  except
    on E:EAbort do
      If E.Message<>'init' then Halt(1);
  end;
  Active:=False;
  WriteLn('init=',Started,' final=',Finished,' body=',Entered);
end.
