import {monitorEventLoopDelay} from 'node:perf_hooks';
import {sample,summary} from './load-stats.mjs';
import {once} from 'node:events';
import {randomBytes} from 'node:crypto';
import {setTimeout as sleep} from 'node:timers/promises';
import pg from 'pg';
import {server, close} from './main.mjs';
import {issueAlerts} from '../hosted/gateway/lib/activity.mjs';
import {send} from '../hosted/gateway/lib/blood.mjs';

// Deliberately no remote target parameter or real delivery identity.
if (!/^postgresql:\/\/postgres@localhost:55344\/gaon_mobile_pilot\?host=\/tmp\/gaon\.[A-Za-z0-9]{8}$/.test(process.env.DATABASE_URL))
  throw Error('Run using bash mobile/pilot.sh load');
const db=new pg.Client({connectionString:process.env.DATABASE_URL});
const api=server({citizenOnly:true}).listen(0,'127.0.0.1',2048);
await once(api,'listening');
const url='http://127.0.0.1:'+api.address().port+'/v1';
const bodies=[{action:'feed'},{action:'feed',mine:true,activity:true},{action:'board',section:'blood'},
  {action:'village',kind:'notice'},{action:'match',text:'water pipe broken',ward:1,category:'water'}];
const installations=Array.from({length:3000},()=>randomBytes(32).toString('hex'));
let cursor=0;
const delay=monitorEventLoopDelay({resolution:10});
delay.enable();
async function burst(concurrency,rounds,ramp=false,phase='burst'){
  delay.reset();
  const cpu = process.cpuUsage();
  const durations=[];
  const status={};
  const start=performance.now();
  await Promise.all(Array.from({length:concurrency},async(_,index)=>{
    if(phase==="village")await sleep(index*20);
    else if(ramp)await sleep(Math.floor(index/25)*20);
    for(let n=0;n<rounds;n++){
      const i=cursor++;
      const t=performance.now();
      let code='transport';
      try {
        const r=await fetch(url,{method:'POST',signal:AbortSignal.timeout(15000),redirect:'error',
          headers:{'content-type':'application/json','x-installation':installations[i%3000]},
          body:JSON.stringify(bodies[i%bodies.length])});
        await r.json();
        code=r.status;
      } catch (e) {code=e.cause?.code??e.name;}
      status[code]=(status[code]??0)+1;
      durations.push(performance.now()-t);
    }
  }));
  const elapsed=performance.now()-start;
  const used=process.cpuUsage(cpu);
  const row={phase,ramp,status,...sample(durations,status,elapsed,concurrency),
    cpuCores:Math.round((used.user+used.system)/elapsed/10)/100,
    loopDelayMs:Math.ceil(delay.max/1e6),
    rssMiB:Math.round(process.memoryUsage().rss/1048576)};
  console.log(JSON.stringify(row));
  return row;
}
try{
  await db.connect();
  await db.query(`insert into mysociety.reports
    (ticket_code,receipt_token_hash,ward_id,category,landmark,description,visibility,created_at)
    select 'MS-'||lpad(i::text,18,'0'),lpad(i::text,64,'0'),1,'water','Hidden',
    'Water pipe broken '||i,'APPROVED',now()-i*interval '1 minute' from generate_series(1,3105) i`);
  await db.query('analyze mysociety.reports');
  const baseline=await burst(50,2,false,'baseline');
  for(const n of [150,500,1000]) await burst(n,2);
  for(const ramp of [false,true]){
    if(ramp) for(const n of [500,1000]) await burst(n,3,true);
    const recovery=await burst(50,2,false,'recovery');
    console.log(JSON.stringify({afterRamp:ramp,baselineP95ms:baseline.p95ms,
      recoveryP95ms:recovery.p95ms,recoveryErrors:recovery.errors}));
  }
  // One request per installation spread over a minute.
  cursor=0;
  await burst(3000,1,true,'village');
  const alerts=issueAlerts({action:'approve',ref:'AG-1',topics:installations.map(x=>'gi_'+x)});
  const fake=async()=>Response.json({access_token:'mock',accessToken:'mock'});
  for(let n=0;n<alerts.length;n+=4) await Promise.all(alerts.slice(n,n+4).map(m=>send(m,'mock',true,fake)));
  console.log('Mocked FCM conditions',alerts.length);
  if(process.env.GAON_SOAK==='1'){
    const soak=summary();
    const end=performance.now()+4*3600000;
    while(performance.now()<end){
      soak.add(await burst(50,1,false,'soak'));
      await sleep(10000);
    }
    console.log(JSON.stringify({phase:'soak_complete',...soak.report()}));
  }
}finally{
  delay.disable();
  api.close();
  await db.end();
  await close();
}
