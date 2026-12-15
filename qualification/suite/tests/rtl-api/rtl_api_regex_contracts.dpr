program rtl_api_regex_contracts;
{$APPTYPE CONSOLE}
{$IFDEF FPC}{$CODEPAGE UTF8}{$ENDIF}
uses System.SysUtils, System.RegularExpressions{$IFDEF FPC}, System.RegularExpressionsCore{$ENDIF};
procedure Check(Condition: Boolean; const MessageText: string);
begin
  If not Condition then
    raise Exception.Create(MessageText);
end;
type
  TEvaluator = class
    Calls: Integer;
    Fail: Boolean;
    function Evaluate(const Match: TMatch): string;
    function Expand(const Match: TMatch): string;
  end;
function TEvaluator.Evaluate(const Match: TMatch): string;
begin
  Inc(Calls);
  If Fail then
    raise Exception.Create('expected evaluator failure');
  Result := '<' + Match.Value + '>';
end;
function TEvaluator.Expand(const Match: TMatch): string;
begin
  Result := Match.Result('<${one}\n${two}>') + '$1';
end;
procedure CheckTemplates;
type
  TToken = record
    Source, Expanded: string;
  end;
const
  { Complete tokens, including the forms that emit a literal marker.
    A substitution must leave the following token intact. }
  Tokens: array[0..21] of TToken = (
    (Source:'\n'; Expanded:'\n'), (Source:'\q'; Expanded:'\q'), (Source:'$q'; Expanded:'$q'),
    (Source:'\\'; Expanded:'\'), (Source:'\$'; Expanded:'$'), (Source:'$$'; Expanded:'$'),
    (Source:'$0'; Expanded:'aBcd'), (Source:'\1'; Expanded:'aB'), (Source:'$2'; Expanded:'cd'),
    (Source:'\9'; Expanded:''), (Source:'$+'; Expanded:'cd'), (Source:'$&'; Expanded:'aBcd'),
    (Source:'$_'; Expanded:'XaBcdY'), (Source:'$'''; Expanded:'Y'), (Source:'$'#96; Expanded:'X'),
    (Source:'${word}'; Expanded:'aB'), (Source:'\g<word>'; Expanded:'aB'),
    (Source:'${missing}'; Expanded:'${missing}'), (Source:'\g<missing>'; Expanded:''),
    (Source:'\U1'; Expanded:'AB'), (Source:'\l1'; Expanded:'ab'), (Source:'\F2'; Expanded:'Cd'));
  Newlines = '\r\n?|\n';
  Subject = 'XaBcdY';
  Pattern = '(?<word>aB)(?<part2>cd)';
var
  R: TRegEx;
  M: TMatch;
  I, J: Integer;
  S, Marker, Text: string;

  procedure Expect(const Template, Expanded: string);
  begin
    Check(R.Replace(Subject, Template) = 'X' + Expanded + 'Y', 'template [' + Template + ']');
  end;

begin
  Check(TRegEx.Replace('A'#10'B', Newlines, '\n') = 'A\nB', 'literal backslash n');
  S := TRegEx.Replace('top'#13#10'  key=value'#10#10'  end'#13, Newlines, '\n');
  S := TRegEx.Replace(S, ' *\\n *', '\n');
  S := TRegEx.Replace(S, '(\\n)+', '\n');
  Check(S = 'top\nkey=value\nend\n', 'escaped multiline field');
  R := TRegEx.Create(Newlines);
  Check(R.Replace('a'#10'b'#13'c', '\n', 1) = 'a\nb'#13'c', 'bounded replacement');
  Check(R.Replace('a'#13#10'b'#10'c', '\n', 0) = 'a\nb\nc', 'unbounded replacement');
  Check(TRegEx.Replace('ab', '(?=.)', '\n', []) = '\na\nb', 'zero-width with literal');
  R := TRegEx.Create(Pattern);
  Expect('', '');
  Expect('C:\temp\new\', 'C:\temp\new\');
  Expect('\r\n\t\q\я\🙂', '\r\n\t\q\я\🙂');
  Expect('до'#0'\n$1'#0'после', 'до'#0'\naB'#0'после');
  Expect('a$$b\$c\\d$', 'a$b$c\d$');
  Expect('$$1/\$1/\\1/$$$1', '$1/$1/\1/$aB');
  Expect('\n$1\t\2$0', '\naB\tcdaBcd');
  Expect('$&|\&|$+|\+|$_|\_', 'aBcd|aBcd|cd|cd|XaBcdY|\_');
  Expect('$' + #96 + '\' + #96 + '$''\''', 'XXYY');
  Expect('$01-$12-$99-\0001', 'aB-aB2-9-aBcd01');
  Expect('${word}|${part2}|\g<word>|\g<part2>', 'aB|cd|aB|\g<part2>');
  Expect('${1}${02}${9}|\{1}\{word}', 'aBcd|\{1}\{word}');
  Expect('${WORD}|\g<WORD>|${absent}|\g<absent>', '${WORD}||${absent}|');
  Expect('${}|${x|${1x}|\g<>|\g<word|\g<a$2>', '${}|${x|${1x}|\g<>|\g<word|\g<acd>');
  Expect('${2147483648}', '${2147483648}');
  {$IFDEF FPC}
  Expect('${4294967297}', '${4294967297}');
  {$ENDIF}
  Expect('${', '${');
  Expect('\g<', '\g<');
  Expect('\U1\l1\F1\i2|\u1\L1\f1\I2', 'ABabAbCd|ABabAbCd');
  Expect('\U$1|\Lx|\i|\F|\U&', '\UaB|\Lx|\i|\F|\U&');
  for I := Low(Tokens) to High(Tokens) do
    for J := Low(Tokens) to High(Tokens) do
      Expect(Tokens[I].Source + Tokens[J].Source, Tokens[I].Expanded + Tokens[J].Expanded);
  for I := 0 to 127 do
  begin
    Marker := Char(I);
    Text := Marker + ':$1';
    if not CharInSet(Char(I), ['0'..'9', '$', '&', '+', #96, '''', '_']) then
      Expect('$' + Text, '$' + Marker + ':aB');
    if not CharInSet(Char(I), ['0'..'9', '$', '&', '+', #96, '''', '\']) then
      Expect('\' + Text, '\' + Marker + ':aB');
  end;
  Check(TRegEx.Replace('Abc-ёж кот', '(.+)', '\U1|\L1|\I1') = 'ABC-ЁЖ КОТ|abc-ёж кот|Abc-Ёж Кот', 'Unicode case');
  Check(TRegEx.Replace('ςİƛ', '(.+)', '\U1\L1') = 'ςİƛςİƛ', 'preserve non-reversible and newer mappings');
  Check(TRegEx.Replace('𐐨𐐀', '(.+)', '\U1\L1') = '𐐀𐐀𐐨𐐨', 'supplementary case pairs');
  Check(TRegEx.Replace('a bc de', '(.+)', '\I1/\F1') = 'A Bc De/A bc de', 'single-letter word');
  Check(TRegEx.Replace('ABCDEFGHIJKL', '(A)(B)(C)(D)(E)(F)(G)(H)(I)(J)(K)(L)',
    '$10$123\l11$13${11}') = 'JL3kA3K', 'two-digit groups');
  Check(TRegEx.Replace('aB', '(?<name>a)(?<Name>B)', '${Name}\g<name>') = 'Ba', 'exact group names');
  Check(TRegEx.Replace('b a', '(?<one>a)|(?<two>b)', '<${one}:${two}:$+>') = '<:b:b> <a::a>', 'unmatched groups');
  Check(TRegEx.Replace('ab', '(.)', '<$_>') = '<ab><<ab>b>', 'subject after earlier substitution');
  Check(TRegEx.Replace('ab', '(.)', '<$' + #96 + '>') = '<><<>>', 'prefix after earlier substitution');
  Check(TRegEx.Replace('ab', '(.)', '<$''>') = '<b><>', 'suffix after earlier substitution');
  Check(TRegEx.Replace('x\a', '(a)', '$' + #96 + '1') = 'x\xa', 'prefix ends with an escape');
  Check(TRegEx.Replace('a', '(a)', '$$$' + #96 + '1') = 'a', 'empty prefix after a literal dollar');
  Check(TRegEx.Replace('$2\n', '(.+)', '$1') = '$2\n', 'captures are data');
  M := TRegEx.Match('a', '(?<one>a)(?<two>b)?');
  Check(M.Result('${one}\n${two}') = 'a\n', 'match replacement with trailing optional name');
  {$IFDEF FPC}
  Check(M.Result_('\n$1') = '\na', 'legacy match replacement');
  {$ENDIF}
end;

procedure CheckReuse;
var R: TRegEx; E: TEvaluator; Failed: Boolean;
    {$IFDEF FPC}Core: TPerlRegEx; Ignored: string; M: TMatch;{$ENDIF}
begin
  R := TRegEx.Create('a');
  E := TEvaluator.Create;
  try
    Check(R.Replace('aa', E.Evaluate) = '<a><a>', 'callback replacement');
    Check((R.Replace('aa', 'B') = 'BB') and (E.Calls = 2), 'callback does not survive its call');
    Check(R.Replace('a---a', E.Evaluate) = '<a>---<a>', 'replacement preserves a longer gap');
    Check(R.Replace('aa---a', '') = '---', 'shrinking adjacent and separated replacements');
    Check(TRegEx.Replace('ab', '(?=.)', '_', []) = '_a_b', 'zero-length insertion');
    Check((R.Replace('aa', 'B', 0) = 'BB') and (R.Replace('aa', E.Evaluate, 0) = '<a><a>'), 'zero count means unlimited');
    Check(R.Replace('aa', E.Evaluate, -1) = '<a><a>', 'negative replacement count is unlimited');
    Check(R.Replace('aa', E.Evaluate, 1) = '<a>a', 'bounded callback replacement');
    Check(R.Replace('aa', 'B') = 'BB', 'bounded callback is released');
    Check(TRegEx.Replace('ab a', '(?<one>a)(?<two>b)?', E.Expand) = '<a\nb>$1 <a\n>$1',
      'only explicit match expansion interprets the callback text');
    E.Fail := True;
    Failed := False;
    try R.Replace('a', E.Evaluate); except on Ex: Exception do Failed := True; end;
    Check(Failed and (R.Replace('a', 'B') = 'B'), 'reuse after evaluator exception');
  finally
    E.Free;
  end;
  {$IFDEF FPC}
  Core := TPerlRegEx.Create;
  try
    M := Default(TMatch);
    Failed := False;
    try Ignored := M.Result('$1'); except on Ex: ERegularExpressionError do Failed := True; end;
    Check(Failed, 'default match has no matcher');
    Core.RegEx := 'a';
    Core.Subject := 'a';
    Check(Core.Match, 'core initial pattern');
    Core.RegEx := 'b';
    Core.Subject := 'b';
    Check(Core.Match and (Core.MatchedText = 'b'), 'new pattern invalidates compiled code');
    Check(not Core.Match and not Core.FoundMatch, 'failed search clears success state');
    Failed := False;
    try Ignored := Core.Groups[0]; except on Ex: ERegularExpressionError do Failed := True; end;
    Check(Failed, 'group access after failure reports missing match');
    Failed := False;
    try Ignored := Core.MatchedText; except on Ex: ERegularExpressionError do Failed := True; end;
    Check(Failed, 'matched text after failure reports missing match');
    Core.RegEx := '(?<one>a)?(?<two>b)';
    Core.Subject := 'bab';
    Core.Replacement := '${one}$2\9';
    Check(Core.Match, 'first optional capture');
    Core.StoreGroups;
    Check((Core.Groups[1] = '') and (Core.GroupOffsets[1] = 1) and (Core.GroupLengths[1] = 0),
      'absent group in stored match');
    Check(Core.ComputeReplacement = 'b', 'absent and out-of-range stored groups');
    Check(Core.MatchAgain and (Core.ComputeReplacement = 'ab'), 'stored groups expire on next match');
    Failed := False;
    try Ignored := IntToStr(Core.GroupOffsets[3]); except on Ex: ERegularExpressionError do Failed := True; end;
    Check(Failed, 'offset past the last capture');
    Failed := False;
    try Ignored := IntToStr(Core.GroupLengths[-1]); except on Ex: ERegularExpressionError do Failed := True; end;
    Check(Failed, 'negative capture index');
    Core.Subject := 'abc';
    Core.Replacement := '<$' + #96 + '>/$''';
    Check(Core.ComputeReplacement = '<>/abc', 'context before matching');
    Core.Options := [preLiteral];
    Core.RegEx := 'a+';
    Core.Subject := 'a+';
    Check(Core.Match and (Core.MatchedText = 'a+'), 'literal pattern');
    Core.Options := [preLiteral, preCaseLess];
    Core.Subject := 'A+';
    Check(Core.Match and (Core.MatchedText = 'A+'), 'caseless literal pattern');
  finally
    Core.Free;
  end;
  {$ENDIF}
end;
var M: TMatch; Matches: TMatchCollection; S: string; I: Integer; Failed: Boolean;
begin
  Check(TRegEx.IsMatch('foo123', '\d+'), 'numeric match');
  Check(not TRegEx.IsMatch('foo', '\d+'), 'negative match');
  M := TRegEx.Match('цена=123.45;', '(?<=цена=)(?<amount>\d+\.\d+)(?=;)');
  Check(M.Success and (M.Value = '123.45'), 'lookaround');
  Check((M.Index = 6) and (M.Length = 6), 'UTF-16 indexes');
  Check(M.Groups['amount'].Success and (M.Groups['amount'].Value = '123.45'), 'named group');
  Check(TRegEx.IsMatch('ПрИвЕт', '^привет$', [roIgnoreCase]), 'Unicode case folding');
  S := #$D83D#$DE00 + 'ab';
  M := TRegEx.Match(S, 'ab');
  Check(M.Success and (M.Index = 3) and (M.Length = 2), 'surrogate code-unit offsets');
  Check(TRegEx.Replace('a12b34', '(\d+)', '<$1>') = 'a<12>b<34>', 'captured replacement');
  Matches := TRegEx.Matches('one two three', '\w+');
  Check((Matches.Count = 3) and (Matches[2].Value = 'three'), 'all matches');
  Matches := TRegEx.Matches('a' + #13 + 'b' + #10 + 'c' + #13#10 + 'd', '^.', [roMultiLine]);
  Check(Matches.Count = 4, 'multiline treats CR, LF and CRLF as line endings');
  Matches := TRegEx.Matches('ab', '(?=.)');
  Check(Matches.Count = 0, 'default excludes empty matches');
  Matches := TRegEx.Matches('ab', '(?=.)', []);
  Check(Matches.Count = 2, 'explicit empty matches make forward progress');
  Matches := TRegEx.Matches(S, '(?=.)', []);
  Check((Matches.Count = 4) and (Matches[1].Index = 2), 'default uses UTF-16 code units');
  {$IFDEF FPC}
  Matches := TRegEx.Matches(S, '(*UTF)(?=.)', []);
  Check((Matches.Count = 3) and (Matches[1].Index = 3), 'explicit UTF advances over surrogate pair');
  {$ENDIF}
  M := TRegEx.Match('ab', 'z');
  Check(not M.NextMatch.Success, 'no next match after failure');
  Matches := TRegEx.Matches(StringOfChar('x', 40), 'x');
  M := Matches[0];
  Matches := TRegEx.Matches('nothing', 'z');
  Check(M.Success and (M.Index = 1) and (M.Value = 'x'), 'saved match survives collection release');
  Check(not M.NextMatch.Success, 'collection matcher has been exhausted');
  M := TRegEx.Match('a' + #0 + 'b', 'b');
  Check(M.Success and (M.Index = 3), 'embedded NUL is data');
  for I := 1 to 100 do begin
    Failed := False;
    try
      TRegEx.IsMatch('test', '[');
    except
      on E: Exception do begin
        Failed := True;
        Check(Length(E.Message) > 5, 'useful invalid-pattern message');
        {$IFDEF FPC}
        Check(Pos('missing terminating ]', E.Message) > 0, 'complete engine error description');
        {$ENDIF}
      end;
    end;
    Check(Failed, 'invalid pattern is rejected');
    Check(TRegEx.IsMatch('ok123', '^ok\d+$'), 'error path leaves next compile intact');
  end;
  CheckTemplates;
  CheckReuse;
  Writeln('RTL_API_REGEX_CONTRACTS_OK');
end.
