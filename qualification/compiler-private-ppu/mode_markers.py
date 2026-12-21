"""A uses clause must leave the caller's conditional compilation state intact."""
import os


def check_mode_markers(command, output, run):
    # Every character in the output identifies one enabled macro. Test both
    # the expected marker and the absence of markers from dependencies.
    markers = ('FPC_DELPHI', 'FPC_OBJFPC', 'FPC_UNLEASHED', 'FPC_TP', 'FPC_MACPAS',
               'FPC_ISO', 'FPC_EXTENDEDPASCAL', 'UNICODE', 'FPC_UNICODESTRINGS', 'EXPORTED')
    stamp = ', '.join("{$ifdef " + macro + "}'" + letter + "'{$else}''{$endif}"
                      for macro, letter in zip(markers, 'DOUTMIEusX'))
    cases = [
        # Command-line mode, caller directives, dependency directives, expected caller state.
        ('objfpc', '', '{$mode delphi}', 'Ous'),
        ('unleashed', '', '{$mode delphi}', 'Uus'),
        ('delphi', '{$mode objfpc}', '{$mode unleashed}', 'Ous'),
        ('delphi', '{$undef FPC_DELPHI}', '{$mode objfpc}', 'us'),
        ('delphi', '', '{$modeswitch unicodestrings-}', 'Dus'),
        ('delphi', '', '{$modeswitch ansistrings+}', 'Dus'),
        ('delphi', '{$mode macpas}', '{$mode macpas}{$modeswitch unicodestrings-}{$define EXPORTED}', 'MusX'),
        ('delphi', '{$mode macpas}', '{$mode macpas}{$modeswitch unicodestrings-}{$undef UNICODE}', 'Ms'),
        ('delphi', '{$mode macpas}', '{$mode macpas}{$undef UNICODE}{$modeswitch unicodestrings-}', 'Ms'),
        ('delphi', '{$mode macpas}',
         '{$mode macpas}{$modeswitch unicodestrings-}{$setc UNICODE := true}{$undefc FPC_UNICODESTRINGS}', 'Mu'),
        ('delphi', '', '{$macro on}{$define UNICODE:=42}{$modeswitch unicodestrings-}', 'Dus'),
    ]
    for mode in ('delphi', 'objfpc', 'unleashed', 'tp', 'fpc', 'macpas', 'iso', 'extendedpascal'):
        cases.append(('delphi', '{$mode delphi}', '{$mode ' + mode + '}', 'Dus'))

    for index, (mode, caller, imported, expected) in enumerate(cases):
        work = output / str(index)
        work.mkdir(parents=True)
        unit = work / 'other.pas'
        # A disabled substitution macro must leave its identifier available.
        body = 'const Unicode = 123;' if '{$macro on}' in imported else ''
        unit.write_text(f'unit other;\n{imported}\ninterface\nimplementation\n{body}\nend.\n')
        source = work / 'app.dpr'
        source.write_text(f'program app;\n{caller}\nuses other;\nbegin WriteLn({stamp}); end.\n')
        options = command + ['-M' + mode, '-Fu' + str(work), '-FU' + str(work), '-FE' + str(work)]
        for phase in ('source', 'ppu'):
            if phase == 'ppu':
                # The second build cannot silently recompile the dependency.
                unit.rename(work / 'other.hidden')
            run(options + [str(source)], work, work / (phase + '-build.log'))
            exe = work / ('app.exe' if os.name == 'nt' else 'app')
            got = run([str(exe)], work, work / (phase + '-run.log')).strip()
            if got != expected:
                raise AssertionError((mode, caller, imported, phase, expected, got))
