import {test} from 'node:test';
import assert from 'node:assert/strict';
import {wake} from './backend/wake.mjs';

test('only an old marker skips SQL, with mandatory reconciliation and no private data',async()=>{
  let time=Date.UTC(2026,1,1,6,1),last=time-3600000;
  const env={GAON_TARGET:'staging',GAON_WAKE_URL:'https://fake.blob.core.windows.net/gaon-recovery/staging?se=2027-01-01'};
  const marker=wake(env,async(url,options)=>{
    assert.equal(options.redirect,'error');
    if(options.method==='PUT'){assert.equal(options.body,'');last=time;}
    return new Response(null,{headers:{date:new Date(time).toUTCString(),'last-modified':new Date(last).toUTCString()}});
  },()=>time);
  assert.equal(await marker.idle(),true);
  await marker.arm();
  assert.equal(await marker.idle(),false);
  time+=29*60000;
  assert.equal(await marker.idle(),false);
  time+=2*60000;
  assert.equal(await marker.idle(),true);
  time+=28*60000;
  assert.equal(await marker.idle(),false);
  time=Date.UTC(2026,11,31,23,57);
  assert.equal(await marker.idle(),false);
});
test('storage failure falls back to SQL and a failed arm cannot acknowledge work',async()=>{
  const url='https://fake.blob.core.windows.net/gaon-recovery/staging?se=2030-01-01';
  const now=()=>Date.UTC(2026,1,1,6,1);
  let attempts=0;
  for (const target of ['staging','production']){
    const marker=wake({GAON_TARGET:target,GAON_WAKE_URL:url},async()=>{attempts++;throw Error('unavailable')},now);
    assert.equal(await marker.idle(),false);
    await assert.rejects(marker.arm(),/marker unavailable/);
  }
  assert.equal(attempts,3);
  assert.equal(await wake({}).idle(),false);
});
