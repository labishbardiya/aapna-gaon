import {test} from 'node:test';
import assert from 'node:assert/strict';
import {evaluate} from './ops/window-health.mjs';

const api = {requests:100, failures:1, p95ms:1500};
const tick = {observedAt:Date.now(),metric:'gaon_recovery', failures:0, outstanding:1, overdue:180};
const read = (...rows) => evaluate(rows.map(row=>JSON.stringify({target:'staging', ...row})), 'staging');
test('distinguish missing heartbeat, no session reports, and healthy thresholds', async()=>{
  const report = await read(api,tick);
  assert.equal(report.clearPercent,null);
  assert.deepEqual(report.alerts,[]);
  assert.deepEqual((await read(api)).alerts,['missing_heartbeat']);
  await assert.rejects(read(api,{...tick,target:'pilot'}));
  await assert.rejects(read(tick));
  await assert.rejects(read(api,api));
});
test('synthetic failures return only aggregate values',async()=>{
  const report = await read({...api,failures:2,p95ms:1501},{...tick,overdue:181},
    {metric:'previous_flutter_session',result:'error',note:'fictional private text'});
  assert.deepEqual(report.alerts,['api_latency','api_errors','delivery','flutter_errors']);
  assert.equal(report.clearPercent,0);
  assert.ok(!JSON.stringify(report).includes('fictional'));
});

test('stale recovery logs cannot hide an outage or prolong an old failure',async()=>{
  const now=1000000;
  const check=(...events)=>evaluate([api,...events].map(row=>
    JSON.stringify({target:'staging',...row})), 'staging',now);
  const old={...tick,observedAt:now-600000,failures:1};
  assert.deepEqual((await check(old)).alerts,['missing_heartbeat']);
  assert.deepEqual((await check(old,{...tick,observedAt:now-599999})).alerts,[]);
  for (const observedAt of [undefined,now+1,'bad'])
    await assert.rejects(check({...tick,observedAt}));
});
