{$ifndef ALLPACKAGES}
{$mode objfpc}{$H+}
program fpmake;

uses {$ifdef unix}cthreads,{$endif} fpmkunit;

Var
  P : TPackage;
  T : TTarget;
begin
  With Installer do
    begin
{$endif ALLPACKAGES}

    P:=AddPackage('vcl-compat');
    P.ShortName:='vcl';
    P.Author := 'Michael Van Canneyt';
    P.License := 'LGPL with modification';
    P.HomepageURL := 'www.freepascal.org';
    P.Email := '';
    P.Description := 'Various non-visual VCL compatibility units.';
    P.OSes := [beos,haiku,freebsd,darwin,iphonesim,ios,solaris,netbsd,openbsd,linux,win32,win64,wince,aix,amiga,aros,morphos,dragonfly,android,wasip1,wasip1threads];
    if Defaults.CPU=jvm then
      P.OSes := P.OSes - [java,android];

{$ifdef ALLPACKAGES}
    P.Directory:=ADirectory;
{$endif ALLPACKAGES}
    P.Version:='3.3.1';
    P.Dependencies.Add('fcl-base');
    P.Dependencies.Add('fcl-xml');
    P.Dependencies.Add('fcl-web');
    P.Dependencies.Add('rtl-extra');
    P.Dependencies.Add('rtl-objpas');
    P.Dependencies.Add('rtl-generics');
    P.Dependencies.Add('fcl-json');
    P.Dependencies.Add('fcl-hash');
    P.Dependencies.Add('hash');
    P.Dependencies.Add('libffi',[Linux]);
    if Defaults.CPU=aarch64 then P.Dependencies.Add('libffi',[darwin]);
    P.Dependencies.Add('libpcre',[Win64,Linux,darwin]);
    P.Dependencies.Add('wasm-utils',[wasip1,wasip1threads]);
    if (Defaults.OS=darwin) and (Defaults.CPU=aarch64) then
      begin
        P.SourcePath.Add('src/darwin');
        T:=P.Targets.AddUnit('posix.systypes.pp',[darwin]);
        T:=P.Targets.AddUnit('posix.time.pp',[darwin]);
        T:=P.Targets.AddUnit('posix.systime.pp',[darwin]);
        T:=P.Targets.AddUnit('posix.errno.pp',[darwin]);
        T:=P.Targets.AddUnit('posix.unistd.pp',[darwin]);
        T:=P.Targets.AddUnit('posix.stdio.pp',[darwin]);
        T:=P.Targets.AddUnit('posix.fcntl.pp',[darwin]);
        T:=P.Targets.AddUnit('posix.sysstat.pp',[darwin]);
        T:=P.Targets.AddUnit('posix.sysmman.pp',[darwin]);
        T:=P.Targets.AddUnit('posix.dlfcn.pp',[darwin]);
        T:=P.Targets.AddUnit('posix.syssocket.pp',[darwin]);
        T:=P.Targets.AddUnit('posix.netinetin.pp',[darwin]);
        T:=P.Targets.AddUnit('posix.arpainet.pp',[darwin]);
        T:=P.Targets.AddUnit('posix.netdb.pp',[darwin]);
        T:=P.Targets.AddUnit('posix.poll.pp',[darwin]);
        T:=P.Targets.AddUnit('posix.pthread.pp',[darwin]);
        T:=P.Targets.AddUnit('posix.signal.pp',[darwin]);
      end;
    P.SourcePath.Add('src');
    P.IncludePath.Add('src');
    { System.ZLib shares the RTL reader's native zlib objects. }
    P.ObjectPath.Add('../../rtl/inc/zlib/x86_64-win64',[Win64]);
    P.ObjectPath.Add('../../rtl/inc/zlib/x86_64-linux',[Linux]);
    P.ObjectPath.Add('native/brotli/x86_64-win64',[Win64]);
    P.ObjectPath.Add('native/brotli/x86_64-linux',[Linux]);
    P.ObjectPath.Add('../../rtl/inc/zlib/aarch64-darwin',[aarch64],[darwin]);
    P.ObjectPath.Add('native/brotli/aarch64-darwin',[aarch64],[darwin]);
    P.InstallFiles.Add('native/brotli/aarch64-darwin/moonbrotli_common_constants.o',[aarch64],[darwin],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/aarch64-darwin/moonbrotli_common_context.o',[aarch64],[darwin],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/aarch64-darwin/moonbrotli_common_dictionary.o',[aarch64],[darwin],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/aarch64-darwin/moonbrotli_common_platform.o',[aarch64],[darwin],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/aarch64-darwin/moonbrotli_common_shared_dictionary.o',[aarch64],[darwin],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/aarch64-darwin/moonbrotli_common_transform.o',[aarch64],[darwin],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/aarch64-darwin/moonbrotli_dec_bit_reader.o',[aarch64],[darwin],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/aarch64-darwin/moonbrotli_dec_decode.o',[aarch64],[darwin],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/aarch64-darwin/moonbrotli_dec_huffman.o',[aarch64],[darwin],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/aarch64-darwin/moonbrotli_dec_prefix.o',[aarch64],[darwin],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/aarch64-darwin/moonbrotli_dec_state.o',[aarch64],[darwin],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/aarch64-darwin/moonbrotli_dec_static_init.o',[aarch64],[darwin],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-win64/moonbrotli_common_constants.o',[Win64],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-win64/moonbrotli_common_context.o',[Win64],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-win64/moonbrotli_common_dictionary.o',[Win64],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-win64/moonbrotli_common_platform.o',[Win64],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-win64/moonbrotli_common_shared_dictionary.o',[Win64],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-win64/moonbrotli_common_transform.o',[Win64],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-win64/moonbrotli_dec_bit_reader.o',[Win64],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-win64/moonbrotli_dec_decode.o',[Win64],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-win64/moonbrotli_dec_huffman.o',[Win64],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-win64/moonbrotli_dec_prefix.o',[Win64],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-win64/moonbrotli_dec_state.o',[Win64],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-win64/moonbrotli_dec_static_init.o',[Win64],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-linux/moonbrotli_common_constants.o',[Linux],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-linux/moonbrotli_common_context.o',[Linux],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-linux/moonbrotli_common_dictionary.o',[Linux],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-linux/moonbrotli_common_platform.o',[Linux],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-linux/moonbrotli_common_shared_dictionary.o',[Linux],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-linux/moonbrotli_common_transform.o',[Linux],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-linux/moonbrotli_dec_bit_reader.o',[Linux],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-linux/moonbrotli_dec_decode.o',[Linux],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-linux/moonbrotli_dec_huffman.o',[Linux],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-linux/moonbrotli_dec_prefix.o',[Linux],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-linux/moonbrotli_dec_state.o',[Linux],'$(unitinstalldir)');
    P.InstallFiles.Add('native/brotli/x86_64-linux/moonbrotli_dec_static_init.o',[Linux],'$(unitinstalldir)');


    T:=P.Targets.AddUnit('posix.systypes.pp',[Linux]);
    T:=P.Targets.AddUnit('posix.time.pp',[Linux]);
    T:=P.Targets.AddUnit('posix.systime.pp',[Linux]);
    T:=P.Targets.AddUnit('posix.errno.pp',[Linux]);
    T:=P.Targets.AddUnit('posix.unistd.pp',[Linux]);
    T:=P.Targets.AddUnit('posix.stdio.pp',[Linux]);
    T:=P.Targets.AddUnit('posix.fcntl.pp',[Linux]);
    T:=P.Targets.AddUnit('posix.sysstat.pp',[Linux]);
    T:=P.Targets.AddUnit('posix.sysmman.pp',[Linux]);
    T:=P.Targets.AddUnit('posix.dlfcn.pp',[Linux]);
    T:=P.Targets.AddUnit('posix.syssocket.pp',[Linux]);
    T:=P.Targets.AddUnit('posix.netinetin.pp',[Linux]);
    T:=P.Targets.AddUnit('posix.arpainet.pp',[Linux]);
    T:=P.Targets.AddUnit('posix.netdb.pp',[Linux]);
    T:=P.Targets.AddUnit('posix.poll.pp',[Linux]);
    T:=P.Targets.AddUnit('posix.pthread.pp',[Linux]);
    T:=P.Targets.AddUnit('posix.signal.pp',[Linux]);

    T:=P.Targets.AddUnit('system.permissions.pp');
    T:=P.Targets.AddUnit('system.messaging.pp');
    T:=P.Targets.AddUnit('system.netencoding.pp');
    T:=P.Targets.AddUnit('system.ioutils.pp');
    T.ResourceStrings := True;
    T:=P.Targets.AddUnit('system.devices.pp');
    T:=P.Targets.AddUnit('system.analytics.pp');
    T:=P.Targets.AddUnit('system.ansistrings.pp');
    T:=P.Targets.AddUnit('system.masks.pp');
    T.ResourceStrings := True;
    T:=P.Targets.AddUnit('system.zlib.pp',[Win64,Linux]);
    if Defaults.CPU=aarch64 then T.OSes:=T.OSes+[darwin];
    T:=P.Targets.AddUnit('moon.brotli.pp',[Win64,Linux]);
    if Defaults.CPU=aarch64 then T.OSes:=T.OSes+[darwin];
    T:=P.Targets.AddUnit('system.net.urlclient.pp');
    T.Dependencies.AddUnit('system.netencoding');
    T:=P.Targets.AddUnit('system.imagelist.pp');
    T:=P.Targets.AddUnit('system.diagnostics.pp');
    T:=P.Targets.AddUnit('system.notification.pp');
    T.Dependencies.AddUnit('system.messaging');
    T:=P.Targets.AddUnit('system.json.pp');
    T.ResourceStrings := True;
    
    T:=P.Targets.AddUnit('system.json.types.pp');
    T.Dependencies.AddUnit('system.json');
    
    T:=P.Targets.AddUnit('system.json.builders.pp');
    T.Dependencies.AddUnit('system.json');
    T.Dependencies.AddUnit('system.json.writers');
    T.Dependencies.AddUnit('system.json.readers');
    T.Dependencies.AddUnit('system.json.types');
    
    T:=P.Targets.AddUnit('system.json.readers.pp');
    T.Dependencies.AddUnit('system.json.types');
    T.Dependencies.AddUnit('system.json.utils');
    T.Dependencies.AddUnit('system.json');
    T.Dependencies.AddUnit('system.jsonconsts');

    T:=P.Targets.AddUnit('system.json.utils.pp');
    T.Dependencies.AddUnit('system.json.types');
    T.Dependencies.AddUnit('system.json');
    
    T:=P.Targets.AddUnit('system.json.writers.pp');
    T.Dependencies.AddUnit('system.json.readers');
    T.Dependencies.AddUnit('system.json.types');
    T.Dependencies.AddUnit('system.json.utils');
    T.Dependencies.AddUnit('system.json');
    T.Dependencies.AddUnit('system.jsonconsts');

    T:=P.Targets.AddUnit('system.jsonconsts.pp');
    T:=P.Targets.AddUnit('system.json.serializers.pp');
    T.Dependencies.AddUnit('system.jsonconsts');
    T.Dependencies.AddUnit('system.json.types');
    T.Dependencies.AddUnit('system.json.readers');
    T.Dependencies.AddUnit('system.json.writers');
    
    T:=P.Targets.AddUnit('system.json.converters.pp');
    T.Dependencies.AddUnit('system.json.serializers');
    T.Dependencies.AddUnit('system.json.readers');
    T.Dependencies.AddUnit('system.json.writers');
    T.Dependencies.AddUnit('system.json.types');
    T.Dependencies.AddUnit('system.json.utils');
    T.Dependencies.AddUnit('system.jsonconsts');

    T:=P.Targets.AddUnit('system.pushnotifications.pp');
    T.ResourceStrings := True;
    T.Dependencies.AddUnit('system.messaging');
    T.Dependencies.AddUnit('system.json');
    T:=P.Targets.AddUnit('system.hash.pp');
    T.ResourceStrings := True;
    T:=P.Targets.AddUnit('system.credentials.pp');
    T.ResourceStrings := True;
    T:=P.Targets.AddUnit('system.regularexpressionsconsts.pp',[Win64,Linux,darwin,wasip1,wasip1threads]);
    T.ResourceStrings := True;
    T:=P.Targets.AddUnit('system.regularexpressionscore.pp',[Win64,Linux,darwin,wasip1,wasip1threads]);
    T.Dependencies.AddUnit('system.regularexpressionsconsts',[Win64,Linux,darwin,wasip1,wasip1threads]);
    T:=P.Targets.AddUnit('system.regularexpressions.pp',[Win64,Linux,darwin,wasip1,wasip1threads]);
    T.Dependencies.AddUnit('system.regularexpressionscore',[Win64,Linux,darwin,wasip1,wasip1threads]);
    T:=P.Targets.AddUnit('system.threading.pp',AllOSes-[go32v2,nativent,atari]);
    T.ResourceStrings := True;

{$ifndef ALLPACKAGES}
    Run;
    end;
end.
{$endif ALLPACKAGES}
