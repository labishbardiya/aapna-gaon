import {test} from 'node:test';
import assert from 'node:assert/strict';
import {sample,summary} from '../server/load-stats.mjs';

test('burst and soak summaries count transport failures and preserve peaks',()=>{
  const row=sample(Array.from({length:20},(_,i)=>20-i),{200:18,503:1,transport:1},1000,5);
  assert.deepEqual(row,{requests:20,errors:2,errorPercent:10,p95ms:19,requestsPerSecond:20,concurrency:5});
  const soak=summary();
  soak.add({...row,loopDelayMs:40,rssMiB:80});
  soak.add({...row,p95ms:12,loopDelayMs:30,rssMiB:90});
  assert.deepEqual(soak.report(),{requests:40,errors:4,bursts:2,peakLoopDelayMs:40,peakRssMiB:90,worstBurstP95ms:19});
});
