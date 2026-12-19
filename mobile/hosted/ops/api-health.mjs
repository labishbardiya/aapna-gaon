// Consume Vercel JSON lines without persisting or printing individual requests.
import {createInterface} from 'node:readline';

const projects = {
  staging: 'prj_c4jY7iJFDSHVmYzWGHR1HZnaqKJ9',
  pilot: 'prj_JUwOc9QH8FxfdySV6zO6K4wWvQFb',
};

export async function report(lines,target) {
  if (!Object.hasOwn(projects,target)) throw Error('Unknown target');
  const durations=[];
  let failures=0, count=0, summary;
  for await (const line of lines) {
    const row=JSON.parse(line);
    if (summary) throw Error('Unexpected trailing data');
    if (row.type==='summary') {
      summary=row;
      continue;
    }
    const d=row.data;
    if (row.type!=='invocation') throw Error('Wrong log format');
    if (d.projectId!==projects[target] || d.environment!=='production') throw Error('Wrong environment');
    count++;
    if (d.requestPath!=='/api/v1') continue;
    if (!Number.isFinite(d.functionDurationMs) || d.functionDurationMs<0 ||
        !Number.isInteger(d.httpStatus) || d.httpStatus<100 || d.httpStatus>599)
      throw Error('Incomplete observation');
    durations.push(d.functionDurationMs);
    if (d.httpStatus>=500 || d.errorCode) failures++;
  }
  if (!summary || summary.recordsReturned!==count || summary.pagination?.hasMore!==false ||
      summary.excludedIntervals?.length!==0) throw Error('Incomplete window');
  const requests=durations.length;
  durations.sort((a,b)=>a-b);
  const p95ms=durations[Math.ceil(requests*.95)-1]??null;
  const status=!requests?'idle':failures*100>requests || p95ms>1500?'alert':'ok';
  return {target,status,requests,failures,p95ms};
}

if (import.meta.main) {
  try {
    const result=await report(createInterface({input:process.stdin}),process.argv[2]);
    console.log(JSON.stringify(result));
    if(result.status==='alert') process.exitCode=1;
  } catch {
    console.error('Unable to evaluate complete API window. Check project, time range and pagination.');
    process.exitCode=2;
  }
}
