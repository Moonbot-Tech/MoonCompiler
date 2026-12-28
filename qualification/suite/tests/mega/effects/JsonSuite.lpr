program JsonSuite;
{$mode objfpc}{$H+}
uses
  {$ifdef UNIX}cthreads, cwstring,{$endif}
  consoletestrunner, utcjson, utcjsontypes, utcjsonbuilders, utcjsoniterator,
  utcjsonreaders, utcjsonwriters, utcjsonconverters, utcjsonserializers;
var
  Runner: TTestRunner;
begin
  Runner:=TTestRunner.Create(nil);
  try
    Runner.Initialize;
    Runner.Run;
  finally
    Runner.Free;
  end;
end.
