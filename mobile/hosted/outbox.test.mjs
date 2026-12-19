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
