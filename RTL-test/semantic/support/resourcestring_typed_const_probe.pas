unit resourcestring_typed_const_probe;

{$ifdef FPC}{$codepage cp1251}{$endif}

interface

type
  TRemoteState = (remoteStateFirst, remoteStateSecond);

resourcestring
  RemoteFirst = 'remote first %s';
  RemoteSecond = 'remote second';
  RemoteChar = #$042F;
  {$ifdef FPC}
  RemoteByte = #$DF;
  RemoteGap = #$98;
  {$endif}

const
  RemoteStates: array[TRemoteState] of string = (
    RemoteFirst,
    RemoteSecond);
  RemoteUnicode: UnicodeString = RemoteFirst;
  RemoteSingle: UnicodeString = RemoteChar;
  RemoteAnsi: AnsiString = RemoteSecond;
  RemoteWide: WideString = RemoteSecond;

implementation

end.
