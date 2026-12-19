// Input is one complete, recent window from a single environment. No raw logs.
import {createInterface} from 'node:readline';

const count = v => Number.isSafeInteger(v) && v >= 0;
export async function evaluate(lines, target, now = Date.now()) {
  if (!['pilot', 'staging'].includes(target)) throw Error('Invalid target');
  let sessions = 0, errors = 0, ticks = 0, failures = 0, overdue = 0;
  let api;
  for await (const line of lines) {
    const row = JSON.parse(line);
    if (row.target !== target) throw Error('Mixed targets');
    if (row.metric === 'previous_flutter_session' && ['error', 'clear'].includes(row.result)) {
      sessions++;
      if (row.result === 'error') errors++;
    } else if (row.metric === 'gaon_recovery' && [row.failures,row.outstanding,row.overdue].every(count)) {
      if (!count(row.observedAt) || row.observedAt > now) throw Error("Invalid heartbeat time");
      if (now - row.observedAt >= 600000) continue;
      ticks++;
      failures = Math.max(failures,row.failures);
      overdue = Math.max(overdue,row.overdue);
    } else if (!api && !row.metric && count(row.requests) && count(row.failures) &&
        row.failures <= row.requests && (row.requests ? Number.isFinite(row.p95ms) && row.p95ms >= 0 : row.p95ms === null)) {
      api = {requests:row.requests, failures:row.failures, p95ms:row.p95ms};
    } else throw Error('Invalid window');
  }
  if (!api) throw Error('Missing API summary');
  const alerts = [];
  if (api.p95ms > 1500) alerts.push('api_latency');
  if (api.failures * 100 > api.requests) alerts.push('api_errors');
  if (!ticks) alerts.push('missing_heartbeat');
  if (failures || overdue > 180) alerts.push('delivery');
  if (errors * 100 > sessions) alerts.push('flutter_errors');
  return {target, api, ticks, failures, overdue, sessions,
    clearPercent:sessions ? (sessions-errors)*100/sessions : null, alerts};
}

if (import.meta.main) {
  try {
    const report = await evaluate(createInterface({input:process.stdin}),process.argv[2]);
    console.log(JSON.stringify(report));
    if (report.alerts.length) process.exitCode = 1;
  } catch {
    console.error('Invalid or incomplete health window');
    process.exitCode = 2;
  }
}
