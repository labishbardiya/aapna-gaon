// Transform the existing hourly Logic App without printing credentials or
// replacing the managed identity. The caller controls validation and deployment.
import {readFileSync} from 'node:fs';

const job='gaon-daily-', scheduledTime='T02:15:00Z', graceEndHour=3;

// Evaluate exported execution history without reading job templates or secrets.
export function coverage(executions, now=Date.now()) {
  const day=new Date(now-graceEndHour*3600000).toISOString().slice(0,10);
  const slot=Date.parse(day+scheduledTime);
  const expected=job+slot/60000;
  const ok=executions.some(({name,properties:p})=>name===expected &&
    p.status==='Succeeded' && Date.parse(p.endTime)>now-25*3600000);
  return {day,expected,ok};
}

export function scheduledWatch(current) {
  const definition = structuredClone(current.properties.definition);
  const {Executions, Healthy, Fresh} = definition.actions;
  const trigger = definition.triggers.Hourly;
  if (trigger?.recurrence?.frequency !== 'Hour' || trigger.recurrence.interval !== 1 ||
      !Executions?.inputs?.uri?.includes('/jobs/gaon-daily/executions?') ||
      Healthy?.type !== 'Query' || Fresh?.expression !== "@empty(body('Healthy'))" ||
      !Healthy.inputs.where.includes('addHours(utcNow(),-25)') ||
      current.identity?.type !== 'SystemAssigned' || current.properties.state !== 'Enabled')
    throw Error('Unexpected archive monitor. Review before applying.');
  delete trigger.evaluatedRecurrence;
  // At 03:00 UTC the 02:15 job has had 45 minutes to finish.
  // Scheduled executions use the scheduled Unix minute as their suffix.
  const slot = `concat(formatDateTime(addHours(utcNow(),-${graceEndHour}),'yyyy-MM-dd'),'${scheduledTime}')`;
  const minute = "div(sub(ticks(outputs('Slot')),ticks('1970-01-01T00:00:00Z')),600000000)";
  definition.actions.Slot = {type:'Compose',inputs:'@'+slot,runAfter:{Healthy:['Succeeded']}};
  definition.actions.Scheduled = {
    type:'Query',runAfter:{Slot:['Succeeded']},
    inputs:{from:"@body('Healthy')",where:
      `@equals(item()?['name'],concat('${job}',string(${minute})))`}
  };
  Fresh.runAfter = {Scheduled:['Succeeded']};
  Fresh.expression = "@empty(body('Scheduled'))";
  Fresh.actions.Alert.inputs.runError.message = 'Expected scheduled backup is missing, failed or stale';
  return {location:current.location,identity:{type:'SystemAssigned'},
    properties:{state:'Enabled',parameters:current.properties.parameters,definition}};
}

if (import.meta.main) {
  const current = JSON.parse(readFileSync(0,'utf8'));
  if (process.argv[2]==='--history') {
    const result=coverage(current.value);
    console.log(JSON.stringify(result));
    if (!result.ok) process.exitCode=1;
  } else console.log(JSON.stringify(scheduledWatch(current)));
}
