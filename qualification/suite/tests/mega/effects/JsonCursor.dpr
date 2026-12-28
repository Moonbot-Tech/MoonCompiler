program JsonCursor;
{$ifdef FPC}{$mode delphiunicode}{$else}{$APPTYPE CONSOLE}{$endif}
uses SysUtils, Classes, {$ifdef FPC}StreamEx,{$endif}
  System.JSON, System.JSON.Readers, System.JSON.Writers, System.JSON.Types;

const
  Items='[{"key":"value"}]';
  Doc='{"items":'+Items+',"tail":"ok"}';
var
  Failures: Integer;

procedure Check(OK:Boolean; const Name:string);
begin
  If not OK then begin
    Inc(Failures);
    WriteLn('FAIL ',Name);
  end;
end;

procedure TypedFields;
var
  V: TJSONValue;
  Id: UInt64;
  Counter: UInt32;
  I: Integer;
  D: TDateTime;
  B: Byte;
  W: Word;
  S: SmallInt;
  A: ShortInt;
begin
  V:=TJSONObject.ParseJSONValue('{"hi":18446744073709551615,"u":4294967295,"above":65536,"minus":-1,'+
    '"low":-2147483648,"o":4294967296,"x":18446744073709551616,"d":"2026-10-15T03:00:00+03:00",'+
    '"bad":"bad","byte":255,"word":65535,"s":-32768,"a":-128,"a2":-129,"s2":-32769}');
  try
    Check(V.TryGetValue<UInt64>('hi',Id) and (Id=High(UInt64)),'exact UInt64');
    Check(V.TryGetValue<UInt32>('u',Counter) and (Counter=High(UInt32)),'exact UInt32');
    Check(V.TryGetValue<UInt32>('above',Counter) and (Counter=65536),'above Word');
    Check(V.TryGetValue<Integer>('low',I) and (I=Low(Integer)),'low Integer');
    Check(V.TryGetValue<Word>('word',W) and (W=High(Word)),'high Word');
    Check(V.TryGetValue<Byte>('byte',B) and (B=255),'high Byte');
    Check(V.TryGetValue<SmallInt>('s',S) and (S=-32768),'low SmallInt');
    Check(V.TryGetValue<ShortInt>('a',A) and (A=-128),'low ShortInt');
    Check(not V.TryGetValue<UInt64>('minus',Id),'negative unsigned');
    Check(not V.TryGetValue<UInt64>('x',Id),'past UInt64');
    Check(not V.TryGetValue<UInt32>('o',Counter),'past UInt32');
    Check(not V.TryGetValue<Word>('above',W),'past Word');
    Check(not V.TryGetValue<Byte>('word',B),'past Byte');
    Check(not V.TryGetValue<SmallInt>('s2',S),'below SmallInt');
    Check(not V.TryGetValue<ShortInt>('a2',A),'below ShortInt');
    Check(V.TryGetValue<TDateTime>('d',D) and (D=EncodeDate(2026,10,15)),'UTC instant');
    Check(not V.TryGetValue<TDateTime>('bad',D),'invalid date');
  finally
    V.Free;
  end;
end;

{$ifdef FPC}
procedure InterruptedPair(Nested:Boolean);
var
  W:TJsonObjectWriter;
  Pair:TJSONPair;
  Raised:Boolean;
begin
  W:=TJsonObjectWriter.Create;
  try
    If Nested then W.WriteStartObject;
    W.WritePropertyName('x');
    If Nested then Pair:=TJSONObject(W.JSON).Pairs[0]
    else Pair:=TJSONPair(W.JSON);
    Pair.JsonValue:=TJSONNumber.Create(10);
    Raised:=False;
    try
      W.WriteValue(20);
    except
      on E:EJsonWriterException do Raised:=True;
    end;
    Check(Raised and (Pair.JsonValue.Value='10'),'interrupted value');
    W.WritePropertyName('ok');
    W.WriteValue(30);
    If Nested then W.WriteEndObject;
  finally
    W.Free;
  end;
end;

procedure InterruptedObject;
var
  Root: TJSONObject;
  Reader: TJsonObjectReader;
  Raised: Boolean;
begin
  Root:=TJSONObject.ParseJSONValue('{"a":1,"b":2}') as TJSONObject;
  Reader:=TJsonObjectReader.Create(Root);
  try
    Check(Reader.Read and Reader.Read and (Reader.Path='a'),'pending name');
    Root.RemovePair('a').Free;
    Raised:=False;
    try
      Reader.Read;
    except
      on E:EJsonReaderException do Raised:=True;
    end;
    Check(Raised,'removed property');
    Reader.Rewind;
    Check(Reader.Read and Reader.Read and (Reader.Path='b'),'recover remaining property');
    Root.Pairs[0].JsonString:=TJSONString.Create('renamed');
    Raised:=False;
    try
      Reader.Read;
    except
      on E:EJsonReaderException do Raised:=True;
    end;
    Check(Raised,'renamed property');
    Reader.Rewind;
    Check(Reader.Read and Reader.Read and (Reader.Path='renamed') and Reader.Read,'read renamed field');
  finally
    Reader.Free;
    Root.Free;
  end;
end;
{$endif}

procedure Probe(R:TJsonReader; const Kind:string; Root:TJSONObject);

  procedure Next(Token:TJsonToken; Depth:Integer; const Path:string);
  begin
    Check(R.Read and (R.TokenType=Token),Kind+' token '+Path);
    Check((R.Depth=Depth) and (R.Path=Path),Kind+' position '+Path);
  end;

  procedure ReadFirstName;
  begin
    Next(TJsonToken.StartObject,0,'');
    Next(TJsonToken.PropertyName,1,'items');
    If Root<>nil then
      Check(TJsonObjectReader(R).Current=Root.Pairs[0],Kind+' current pair');
  end;

  procedure Boundary(Limit:Integer);
  var
    Raised: Boolean;
  begin
    R.Rewind;
    R.MaxDepth:=Limit;
    ReadFirstName;
    If Limit=2 then Next(TJsonToken.StartArray,1,'items');
    Raised:=False;
    try
      R.Read;
    except
      on E:EJsonReaderException do Raised:=True;
    end;
    Check(Raised,Kind+' nesting limit '+IntToStr(Limit));
  end;

  procedure CopyToken(const Expected:string; Children:Boolean=True);
  var
    Text: TStringWriter;
    Writer: TJsonTextWriter;
  begin
    Text:=TStringWriter.Create;
    try
      Writer:=TJsonTextWriter.Create(Text);
      try
        Writer.CloseOutput:=False;
        Writer.WriteToken(R,Children);
        Writer.Flush;
        Check(Text.ToString=Expected,Kind+' copy '+Expected);
      finally
        Writer.Free;
      end;
    finally
      Text.Free;
    end;
  end;

begin
  try
    ReadFirstName;
    R.Rewind;
    Check(R.TokenType=TJsonToken.None,Kind+' stale token');
    Check(R.Value.IsEmpty,Kind+' stale value');
    Check((R.Depth=0) and (R.Path=''),Kind+' stale position');
    If Root<>nil then
      Check(TJsonObjectReader(R).Current=Root,Kind+' root after rewind');
    R.Skip;
    ReadFirstName;
    R.Skip;
    Check(R.TokenType=TJsonToken.EndArray,Kind+' skip end');
    Next(TJsonToken.PropertyName,1,'tail');
    If Root<>nil then
      Check(TJsonObjectReader(R).Current=Root.Pairs[1],Kind+' next pair');
    R.Skip;
    Check((R.TokenType=TJsonToken.&String) and (R.Value.AsString='ok'),Kind+' skip scalar');
    If Root<>nil then
      Check(TJsonObjectReader(R).Current=Root.Pairs[1].JsonValue,Kind+' current value');
    R.Rewind;
    ReadFirstName;
    Next(TJsonToken.StartArray,1,'items');
    CopyToken('[',False);
    Next(TJsonToken.StartObject,2,'items[0]');
    Next(TJsonToken.PropertyName,3,'items[0].key');
    Next(TJsonToken.&String,3,'items[0].key');
    Next(TJsonToken.EndObject,2,'items[0]');
    Next(TJsonToken.EndArray,1,'items');
    Next(TJsonToken.PropertyName,1,'tail');
    R.Skip;
    Next(TJsonToken.EndObject,0,'');
    Check(not R.Read and not R.Read,Kind+' stable EOF');
    R.Rewind;
    CopyToken(Doc);
    Check(R.TokenType=TJsonToken.None,Kind+' copy to EOF');
    R.Rewind;
    ReadFirstName;
    CopyToken('"items":');
    Next(TJsonToken.StartArray,1,'items');
    CopyToken(Items);
    Next(TJsonToken.PropertyName,1,'tail');
    Next(TJsonToken.&String,1,'tail');
    CopyToken('"ok"');
    Next(TJsonToken.EndObject,0,'');
    R.Rewind;
    Next(TJsonToken.StartObject,0,'');
    R.Skip;
    Check(R.TokenType=TJsonToken.EndObject,Kind+' skip root');
    Boundary(1);
    Boundary(2);
    R.MaxDepth:=3;
    R.Rewind;
    CopyToken(Doc);
  finally
    R.Free;
  end;
end;

procedure WriterPosition;
var
  W:TJsonObjectWriter;
  Root:TJSONObject;
  Pair:TJSONPair;
begin
  W:=TJsonObjectWriter.Create;
  try
    W.WriteStartObject;
    Root:=TJSONObject(W.JSON);
    W.WritePropertyName('v');
    Check((W.Top=1) and (W.Path='v') and (Root.Count=1),'pending name');
    If Root.Count=0 then Exit;
    Pair:=Root.Pairs[0];
    Check(Pair.JsonValue=nil,'pending value');
    W.WriteStartArray;
    W.WriteStartObject;
    Check((W.Top=3) and (W.Path='v[0]'),'child index');
    W.WriteEndObject;
    Check(W.Path='v[0]','same index after end');
    W.WriteValue(1);
    Check(W.Path='v[1]','index after child');
    W.WriteEndArray;
    Check((Root.Pairs[0]=Pair) and (Pair.JsonValue is TJSONArray),'filled in place');
    W.WritePropertyName('last');
    W.WriteEndObject;
    Check((W.Top=0) and (W.Container=nil),'closed container');
    Check(Root.ToJSON='{"v":[{},1],"last":null}','close pending name');
    W.Rewind;
    W.WriteStartArray;
    W.WriteStartObject;
    W.WritePropertyName('k');
    W.Close;
    Check((W.Top=0) and (W.JSON.ToJSON='[{"k":null}]'),'close open containers');
  finally
    W.Free;
  end;
end;

procedure TextPosition;
var
  Text:TStringWriter;
  W:TJsonTextWriter;
begin
  Text:=TStringWriter.Create;
  try
    W:=TJsonTextWriter.Create(Text);
    try
      W.CloseOutput:=False;
      W.WriteStartObject;
      W.WritePropertyName('raw',False);
      W.WriteRawValue('[1]');
      W.WritePropertyName('last');
      W.Close;
      Check(Text.ToString='{"raw":[1],"last":null}','raw value and close');
    finally
      W.Free;
    end;
  finally
    Text.Free;
  end;
end;

procedure RootPair;
var
  W:TJsonObjectWriter;
  R:TJsonObjectReader;
begin
  W:=TJsonObjectWriter.Create;
  try
    W.WritePropertyName('k');
    W.WriteStartArray;
    W.WriteValue(1);
    W.WriteEndArray;
    R:=TJsonObjectReader.Create(W.JSON);
    try
      Check(R.Read and (R.TokenType=TJsonToken.PropertyName) and (R.Current=W.JSON) and
            (R.Depth=0) and (R.Value.AsString='k'),'standalone pair');
      Check(not R.Read,'pair end');
    finally
      R.Free;
    end;
  finally
    W.Free;
  end;
end;

procedure BinaryValues(W:TJsonWriter);
var Bytes:TBytes;
begin
  Bytes:=nil;
  W.WriteStartArray;
  W.WriteValue(Bytes);
  W.EmptyValueHandling:=TJsonEmptyValueHandling.Null;
  W.WriteValue(Bytes);
  W.WriteValue(TBytes.Create(65));
  W.WriteValue(3);
  W.WriteEndArray;
end;

procedure CheckBinary;
const Expected='["",null,"QQ==",3]';
var
  Text:TStringWriter;
  W:TJsonTextWriter;
  O:TJsonObjectWriter;
begin
  Text:=TStringWriter.Create;
  try
    W:=TJsonTextWriter.Create(Text);
    try
      W.CloseOutput:=False;
      BinaryValues(W);
      W.Flush;
      Check(Text.ToString=Expected,'text bytes '+Text.ToString);
    finally
      W.Free;
    end;
  finally
    Text.Free;
  end;
  O:=TJsonObjectWriter.Create;
  try
    BinaryValues(O);
    Check(O.JSON.ToJSON=Expected,'object bytes '+O.JSON.ToJSON);
  finally
    O.Free;
  end;
end;

procedure EmptyValue;
var
  R: TJsonTextReader;
  W: TJsonTextWriter;
  Text: TStringWriter;
begin
  Text:=TStringWriter.Create;
  try
    W:=TJsonTextWriter.Create(Text);
    try
      W.CloseOutput:=False;
      W.EmptyValueHandling:=TJsonEmptyValueHandling.Null;
      R:=TJsonTextReader.Create(TStringReader.Create('["","normal"]'));
      try
        W.WriteToken(R);
        W.Flush;
        Check(Text.ToString='[null,"normal"]','single empty value');
      finally
        R.Free;
      end;
    finally
      W.Free;
    end;
  finally
    Text.Free;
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
  TypedFields;
  {$ifdef FPC}
  InterruptedObject;
  InterruptedPair(False);
  InterruptedPair(True);
  {$endif}
  EmptyValue;
  CheckBinary;
  RootPair;
  WriterPosition;
  TextPosition;
  If Failures<>0 then Halt(1);
  WriteLn('JSON_CURSOR_PASS');
end.
