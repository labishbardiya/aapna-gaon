// durations are in milliseconds. Keep only the current burst in memory.
export function sample(durations, status, elapsed, concurrency) {
  durations.sort((a,b)=>a-b);
  const requests = durations.length;
  const errors = requests - (status[200] ?? 0);
  return {
    requests,errors,errorPercent:100*errors/requests,
    p95ms:Math.ceil(durations[Math.ceil(requests*.95)-1]),
    requestsPerSecond:Math.round(1000*requests/elapsed),
    concurrency,
  };
}

export function summary() {
  let requests=0,errors=0,peakRssMiB=0,worstBurstP95ms=0,peakLoopDelayMs=0,bursts=0;
  return {
    add(row) {
      requests+=row.requests;
      errors+=row.errors;
      bursts++;
      peakRssMiB=Math.max(peakRssMiB,row.rssMiB);
      peakLoopDelayMs=Math.max(peakLoopDelayMs,row.loopDelayMs);
      worstBurstP95ms=Math.max(worstBurstP95ms,row.p95ms);
    },
    report() {
      return {bursts,requests,errors,peakRssMiB,peakLoopDelayMs,worstBurstP95ms};
    },
  };
}
