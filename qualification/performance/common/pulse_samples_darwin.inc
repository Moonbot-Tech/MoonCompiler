  WaitForStartGate;
  WriteLn('PULSE_CASE program=', ProgramName, ' mode=', Profile.Name,
    ' case=', CaseName, ' layer=', Layer, ' unit=', UnitName,
    ' iterations=', Iterations, ' operations=', UInt64(Iterations) * OperationsPerIteration,
    ' samples=', Profile.Samples, ' oracle=', IntToHex(OracleDigest, 16),
    ' body=', IntToHex(BodyAddress, 16), ' workbody=', IntToHex(NativeUInt(WorkBody), 16), CaseData);
  for Sample := 1 to Profile.Samples do
  begin
    PulseWorkerCpuNs := 0;
    MemoryBefore := PulseReadMemoryMetrics;
    Delta := MeasureOnce(CaseProc, Iterations, Digest);
    MemoryAfter := PulseReadMemoryMetrics;
    if Digest <> ExpectedDigest then
      raise EAbort.Create('digest mismatch: ' + CaseName);
    if (Delta.WallNs = 0) or (Delta.ProcessCpuNs = 0) or (Delta.ThreadCpuNs = 0) then
      raise EAbort.Create('measured interval below timer resolution: ' + CaseName);
    Write('PULSE_SAMPLE program=', ProgramName, ' case=', CaseName, ' sample=', Sample,
      ' iterations=', Iterations, ' operations=', UInt64(Iterations) * OperationsPerIteration,
      ' wall_ns=', Delta.WallNs, ' thread_cpu_ns=', Delta.ThreadCpuNs,
      ' process_cpu_ns=', Delta.ProcessCpuNs, ' resident_bytes=', MemoryAfter.Resident,
      ' footprint_before=', MemoryBefore.Footprint, ' footprint_after=', MemoryAfter.Footprint,
      ' peak_footprint=', MemoryAfter.PeakFootprint);
    if PulseWorkerCpuNs > 0 then
      Write(' worker_cpu_ns=', PulseWorkerCpuNs);
    if (Profile.CooldownMs > 0) and (Sample = Profile.Samples) then
    begin
      Sleep(Profile.CooldownMs);
      MemoryCooled := PulseReadMemoryMetrics;
      Write(' footprint_cooled=', MemoryCooled.Footprint);
    end;
    WriteLn(' digest=', IntToHex(Digest, 16));
  end;
