# Private PPU checksum regression

Run:

```
python run_ppu_private_crc_gate.py --compiler <pp> --config <moon-base.cfg> --output <new-directory>
```

Native x86-64 Win64/Linux, O2. Changing an anonymous nested array in the
producer's private section shifts DefId without changing its interface. The
consumer PPU is preserved between phases. The runner requires a new full CRC,
the original interface CRC, an actual consumer rebuild, and the correct runtime
result; it then reverses the change. This is a targeted invalidation check. It
does not claim that the old compiler necessarily produced a wrong runtime result
for this particular value.

This gate does not measure full product qualification or compilation cost.

The reload checks retain PPUs across source edits in direct and indirect generic
dependency cycles. The indirect matrix crosses Delphi/Unleashed modes, one/three
intermediary units and reversed uses order. Each graph exercises body changes,
record layout changes, indirect interface changes, simultaneous changes in
multiple units and reversal to the original sources. Runtime values must match
each phase; an immediate unchanged rebuild must reuse the fixture PPUs. Initial
PPUs and per-phase compiler/runtime logs remain in the output directory. Each
process has a 60-second timeout.

The mode checks compile each caller once with a dependency's source and
again with only its PPU. Both executables must report the caller's own
language and Unicode markers. MacPas also checks that explicit interface
macros reach the caller while compiler-generated mode changes stay local.
Rebuild old PPUs from source when upgrading. A PPU may already contain
code selected by a wrong conditional or an unwanted exported macro.
