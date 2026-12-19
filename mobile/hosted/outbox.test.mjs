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

test('only monitored drains query health, and only counters cross the gateway',async()=>{
  const calls=[];
  const mock=async({op})=>{
    calls.push(op);
    return op==='health'?{failures:0,outstanding:2,overdue:18,private:'redacted'}:null;
  };
  assert.equal(await recover(mock,null,null,false),undefined);
  assert.deepEqual(calls,['claim','claim','claim','claim']);
  assert.deepEqual(await recover(mock,null,null,true),{failures:0,outstanding:2,overdue:18});
  assert.equal(calls.at(-1),'health');
  await assert.rejects(recover(async({op})=>op==='health'?{}:null,null,null,true),/Invalid/);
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
