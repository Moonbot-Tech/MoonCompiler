  for CaseId:=1 to 11 do
    for I:=0 to 13 do begin
      Mode:=(I*3) mod 7;
      Attempts:=0;
      Assigns:=0;
      try
        case CaseId of
          1: Take(Source);
          2: TakeBoth(Source,Source);
          3: InlineBoth(Source,Source);
          4: WithExtra(Source,Extra);
          5: WithExtra2(Extra,Source);
          6: try TakeBoth(Source,Source); finally Check; end;
          7: try Check; finally TakeBoth(Source,Source); end;
          8: try Take(Source); except on E:EInvalidOp do Halt(20); end;
          9: WithExtra(Source,InnerHandled);
          10: WithExtra2(InnerHandled,Source);
          11: TakeArray(Pair);
        end;
      except
        on E:EAbort do begin
          Check;
          If Length(E.Message)=0 then Halt(16);
          Inc(Caught);
        end;
      end;
      Check;
    end;
