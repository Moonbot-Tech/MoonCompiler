unit OverlayUnit;
{$mode delphi}
interface
type TOverlay = record
  case Integer of
    0: (Whole: Cardinal);
    1: (Lo, Hi: Word)
end;
type TOverlayCopy = type TOverlay;
implementation
end.
