import { upstreamOrigin } from './environment.mjs';
import { alertFor } from './blood.mjs';

export async function remote(payload) {
  if (!process.env.OUTBOX_SECRET || !process.env.PILOT_UPSTREAM) throw Error('Missing configuration');
  const response = await fetch(upstreamOrigin() + '/api/outbox',{
    method:'POST', redirect:'error', signal:AbortSignal.timeout(6000),
    headers:{'content-type':'application/json',authorization:'Bearer '+process.env.OUTBOX_SECRET,
      'x-vercel-protection-bypass':process.env.PILOT_UPSTREAM},
    body:JSON.stringify(payload),
  });
  if (!response.ok) throw Error('Outbox unavailable');
  return (await response.json()).result;
}

export async function deliver(call, identity, send, id) {
  const job = await call({op:'claim',id});
  if (!job) return 'idle';
  let op;
  try {
    const jwt = await identity();
    const current = await call({...job,op:'check'});
    const seconds = current ? Math.min(900,Number(current.expires)-Math.floor(Date.now()/1000)) : 0;
    if (seconds > 0) {
      const msg = alertFor({action:'submitEntry',kind:'need',consent:true,
        publishGroup:true,title:current.title},200,job);
      if (!msg) op='failed';
      else {
        msg.android.ttl = seconds+'s';
        msg.apns.headers['apns-expiration'] = String(Math.min(Number(current.expires),
          Number(msg.apns.headers['apns-expiration'])));
        await send(msg,jwt);
        op='sent';
      }
    } else op='expired';
  } catch (error) {
    op = /^FCM (400|404)$/.test(error?.message) ? 'failed' : 'retry';
  }
  // If this request fails, the lease expires and another invocation can recover.
  const result = await call({...job,op});
  if (result?.state === 'failed') console.error('Blood alert exhausted retries');
  return result?.state ?? 'gone';
}

// Existing callers still get a 204. The monitored scheduler asks for aggregate counters.
export async function recover(call,identity,sender,monitor) {
  let health;
  if (monitor) {
    // This request also triggers private image maintenance on the API.
    // Report the backlog at tick start so late work remains observable.
    const {failures,outstanding,overdue}=await call({op:'health'}) ?? {};
    if (![failures,outstanding,overdue].every(n=>Number.isSafeInteger(n)&&n>=0))
      throw Error('Invalid worker health');
    health={failures,outstanding,overdue};
  }
  const length=Math.min(4,health?.outstanding ?? 4);
  await Promise.all(Array.from({length},()=>deliver(call,identity,sender)));
  return health;
}
