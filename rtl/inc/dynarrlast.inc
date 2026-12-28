{ True if releasing the non-nil array pv transfers element cleanup to us.
  Shared as an expression so both callers branch on the counter directly. }
({$ifdef FPC_REF_ACQUIRE}AcquireRef{$endif}(pv[-1].refcount)=1) or (pv[-1].refcount>0) and
{$ifdef VER3_2}
      declocked(pv[-1].refcount)
{$else}
      (AtomicDecrement(pv[-1].refcount)=0)
{$endif}
