program JsonCursor;
{$ifdef FPC}{$mode delphiunicode}{$else}{$APPTYPE CONSOLE}{$endif}
uses SysUtils, Classes, {$ifdef FPC}StreamEx,{$endif}
  System.JSON, System.JSON.Readers, System.JSON.Types;

const
  Doc='{"items":[{}],"tail":"ok"}';
var
  Failures: Integer;

procedure Check(OK:Boolean; const Name:string);
begin
  If not OK then begin
    Inc(Failures);
    WriteLn('FAIL ',Name);
  end;
end;

procedure Probe(R:TJsonReader; const Kind:string; Root:TJSONObject);
begin
  try
    Check(R.Read and (R.TokenType=TJsonToken.StartObject),Kind+' root');
    Check(R.Read and (R.TokenType=TJsonToken.PropertyName),Kind+' name');
    If Root<>nil then begin
      If (ParamStr(1)='known') and (TJsonObjectReader(R).Current=Root) then
        WriteLn('KNOWN current returns object instead of pair')
      else
        Check(TJsonObjectReader(R).Current=Root.Pairs[0],Kind+' current pair');
    end;
    R.Skip;
    Check(R.TokenType=TJsonToken.EndArray,Kind+' skip end');
    Check(R.Read and (R.TokenType=TJsonToken.PropertyName) and (R.Value.AsString='tail'),Kind+' next name');
    R.Rewind;
    If not R.Read or not R.Read then Halt(2);
    R.Rewind;
    If (ParamStr(1)='known') and (R.TokenType=TJsonToken.PropertyName) and
       not R.Value.IsEmpty and (R.Value.AsString='items') then begin
      R.Skip;
      Check(not R.Read,Kind+' unexpected cursor after stale property');
      WriteLn('KNOWN ',Kind,' stale property consumes root');
      Exit;
    end;
    Check(R.TokenType=TJsonToken.None,Kind+' stale token');
    Check(R.Value.IsEmpty,Kind+' stale value');
    R.Skip;
    Check(R.Read and (R.TokenType=TJsonToken.StartObject),Kind+' skip after rewind');
  finally
    R.Free;
  end;
end;

var
  Root: TJSONObject;
begin
  Root:=TJSONObject.ParseJSONValue(Doc) as TJSONObject;
  try
    Probe(TJsonObjectReader.Create(Root),'object',Root);
    Probe(TJsonTextReader.Create(TStringReader.Create(Doc)),'text',nil);
  finally
    Root.Free;
  end;
  If Failures<>0 then Halt(1);
  WriteLn('JSON_CURSOR_PASS');
end.
