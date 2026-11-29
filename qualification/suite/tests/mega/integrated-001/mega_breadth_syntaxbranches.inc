{ The temporary record in a with statement owns its fields until the body
  exits. A copied interface must survive either exit from that body. }

type
  TBreadthDispatchMemo = record
    Owner: IInterface;
    Text: UnicodeString;
    Key: Int64;
  end;

function BreadthMakeDispatchMemo(Key: Int64): TBreadthDispatchMemo;
begin
  Result.Owner := TBreadthRetiredLease.Create;
  Result.Text := 'memo' + WideChar(OpaqueI($03BB));
  Result.Key := Key + 31;
end;

function BreadthReadDispatchMemo(Key: Int64; Reject: Boolean; out Retained: IInterface): UnicodeString;
var
  LabelText: UnicodeString;
begin
  with BreadthMakeDispatchMemo(Key) do begin
    LabelText := Text + '!';
    Retained := Owner;
    If Reject then
      raise EAbort.Create(LabelText);
    Result := LabelText + ':' + IntToStr(Key);
  end;
end;

procedure RunBreadthWithManagedResult;
var
  Retained: IInterface;
  Mode: Integer;
  Reply, Fault: UnicodeString;
begin
  for Mode := 0 to 1 do begin
    TBreadthRetiredLease.Released := 0;
    Reply := 'old';
    Fault := '';
    try
      Reply := BreadthReadDispatchMemo(OpaqueI(62000000057), OpaqueI(Mode) <> 0, Retained);
    except
      on E: EAbort do Fault := E.Message;
    end;
    If Mode = 0 then
      Check((Reply = 'memo'#$03BB'!:62000000088') and (Fault = ''), 'breadth-with-managed-result-uses-record-key')
    else
      Check((Reply = 'old') and (Fault = 'memo'#$03BB'!'), 'breadth-with-managed-result-unwinds-temporary-after-fault');
    Check((Retained <> nil) and (TBreadthRetiredLease.Released = 0), 'breadth-with-managed-result-copy-keeps-owner-live');
    Retained := nil;
    Check(TBreadthRetiredLease.Released = 1, 'breadth-with-managed-result-balances-temporary-reference');
    Mix(UInt64(Length(Reply)));
  end;
end;

{ One routine uses zero-based indexes while both callers and string sharing
  retain the ordinary one-based view. }

{$ZEROBASEDSTRINGS ON}
function BreadthReplaceZeroBased(var Text: UnicodeString; Index: Integer; Replacement: WideChar): Integer;
begin
  If (Index < Low(Text)) or (Index > High(Text)) then
    Exit(-1);
  Result := Ord(Text[Index]);
  Text[Index] := Replacement;
end;
{$ZEROBASEDSTRINGS OFF}

procedure RunBreadthZeroBasedStringWrites;
var
  Text, Original: UnicodeString;
  Value: Integer;
begin
  Text := 'a' + WideChar(OpaqueI(0)) + #$03BB'Z';
  Original := Text;
  Value := BreadthReplaceZeroBased(Text, Integer(OpaqueI(0)), '#');
  Check((Value = 97) and (Text[1] = '#') and (Text[2] = #0), 'breadth-zero-based-write-first-code-unit-with-neighbor');
  Value := BreadthReplaceZeroBased(Text, Integer(OpaqueI(3)), WideChar($0141));
  Check((Value = 90) and (Text[4] = #$0141), 'breadth-zero-based-write-last-code-unit');
  Value := BreadthReplaceZeroBased(Text, Integer(OpaqueI(4)), '?');
  Check(Value = -1, 'breadth-zero-based-write-rejects-one-past-end');
  Check((Text = '#'#0#$03BB#$0141) and (Original = 'a'#0#$03BB'Z'), 'breadth-zero-based-write-detaches-shared-string');
  Mix(UInt64(Ord(Text[4])));
end;

procedure RunBreadthSyntaxBranchForms;
begin
  RunBreadthWithManagedResult;
  RunBreadthZeroBasedStringWrites;
end;
