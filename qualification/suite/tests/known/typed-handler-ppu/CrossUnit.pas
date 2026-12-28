unit CrossUnit;
{$mode delphiunicode}
interface
uses SysUtils;
procedure Touch; inline;
implementation
procedure Touch;
begin
  try
    raise EAbort.Create('test');
  except
    on E:EAbort do if E.Message<>'test' then Halt(1);
  end;
end;
end.
