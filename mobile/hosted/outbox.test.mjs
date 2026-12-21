import {test} from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {deliver} from './gateway/lib/outbox.mjs';

test('a fresh invocation recovers the same event and stops after acceptance', async () => {
  const id = randomUUID(), attempts = [];
  let state = 'pending';
  const call = async ({op})=>{
    if (op==='claim') return state==='pending' ? {id,lease:randomUUID()} : null;
    if (op==='check') return {title:'AB+',expires:Math.floor(Date.now()/1000)+120};
    state = op==='retry' ? 'pending' : op;
    return {state};
  };
  const run = ()=>deliver(call,async ()=>'mock',async message=>{
    assert.ok(parseInt(message.android.ttl)<=120);
    attempts.push(message.android.notification.tag);
    if (attempts.length===1) throw Error('temporary');
  });
  assert.equal(await run(),'pending');
  assert.equal(await run(),'sent');
  assert.equal(await run(),'idle');
  assert.deepEqual(attempts,[id,id]);
});
test('withdrawals, expiry and terminal errors never enqueue another event',async()=>{
  for (const current of [null,{title:'A+',expires:1},{title:'B+',expires:Date.now()/1000+300}]) {
    let calls=0;
    const result=await deliver(async ({op})=>op==='claim'?{id:randomUUID(),lease:randomUUID()}:
      op==='check'?current:{state:op},async ()=>'mock',async()=>{calls++;throw Error('FCM 400')});
    assert.equal(calls,current?.title==='B+'?1:0);
    assert.equal(result,calls?'failed':'expired');
  }
});

import {recover} from './gateway/lib/outbox.mjs';
import timer from './ops/azure-recovery/tick.js';

test('idle monitored tick performs one health call and returns only counters',async()=>{
  const calls=[];
  const health={failures:1,outstanding:0,overdue:0};
  const mock=async({op})=>{
    calls.push(op);
    return op==='health'?{...health,private:'redacted'}:null;
  };
  assert.deepEqual(await recover(mock,null,null,true),health);
  assert.deepEqual(calls,['health']);
  for(const bad of [{},null,{...health,outstanding:-1},{...health,overdue:1.5}])
    await assert.rejects(recover(async()=>bad,null,null,true),/Invalid/);
});

test('monitor preserves up to four deliveries and reports age at tick start',async()=>{
  const calls=[];
  const health={failures:0,outstanding:5,overdue:200};
  let sends=0;
  const mock=async({op})=>{
    calls.push(op);
    if(op==='health') return health;
    if(op==='claim') return {id:randomUUID(),lease:randomUUID()};
    if(op==='check') return {title:'A+',expires:Math.floor(Date.now()/1000)+120};
    return {state:op};
  };
  assert.deepEqual(await recover(mock,async()=>'mock',async()=>{sends++;},true),health);
  assert.equal(calls[0],'health');
  assert.equal(sends,4);
  assert.equal(calls.filter(op=>op==='sent').length,4);
  calls.length=0;
  assert.equal(await recover(async({op})=>{calls.push(op);return null;},null,null,false),undefined);
  assert.deepEqual(calls,['claim','claim','claim','claim']);
});

test('authenticated Azure timer reports missed deliveries and rejects missing health',async()=>{
  const env={GAON_TARGET:'staging',GAON_WORKER_TOKEN:'x'.repeat(64)};
  const logs=[];
  const log=x=>logs.push(JSON.parse(x));
  let reply;
  const request=async(url,options)=>{
    assert.equal(url,'https://aapna-gaon-gateway-staging.vercel.app/api/drain');
    assert.equal(options.redirect,'error');
    assert.equal(options.headers.authorization,'Bearer '+env.GAON_WORKER_TOKEN);
    assert.equal(options.headers['x-gaon-monitor'],'v1');
    return reply;
  };
  const run=()=>timer.tick(env,request,log);
  const healthy={failures:0,outstanding:1,overdue:10};
  reply=Response.json({...healthy,secret:'sensitive'});
  await run();
  assert.ok(Number.isSafeInteger(logs[0].observedAt));
  assert.deepEqual(logs,[{metric:'gaon_recovery',target:'staging',observedAt:logs[0].observedAt,...healthy}]);
  for(const event of [{failures:1},{overdue:181}]){
    reply=Response.json({...healthy,...event});
    await assert.rejects(run(),/requires attention/);
  }
  reply=new Response(null,{status:204});
  await assert.rejects(run(),/incompatible/);
  reply=Response.json({overdue:0});
  await assert.rejects(run(),/Invalid/);
  await assert.rejects(timer.tick({...env,GAON_TARGET:'other'},request,log),/configuration/);
  await assert.rejects(timer.tick({...env,GAON_WORKER_TOKEN:''},request,log),/configuration/);
});

test('failed queue reads cannot become an empty heartbeat',async()=>{
  const calls=[];
  await assert.rejects(recover(async({op})=>{
    calls.push(op);
    throw Error('SQL down');
  },null,null,true),/SQL down/);
  assert.deepEqual(calls,['health']);
});
