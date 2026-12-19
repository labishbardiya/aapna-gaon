import assert from 'node:assert/strict';
import {test} from 'node:test';
import session from './gateway/api/session.mjs';
test('optional session metrics never echo supplied data',t=>{
  const before=process.env.GAON_METRICS;
  t.after(()=>{if(before===undefined)delete process.env.GAON_METRICS;else process.env.GAON_METRICS=before;});
  const log=t.mock.method(console,'info',()=>{});
  const submit=previous=>session({method:'POST',body:{previous,phone:'private'}},{setHeader(){},status(code){return {end:()=>code}}});
  process.env.GAON_METRICS='0';
  assert.equal(submit('error'),400);
  process.env.GAON_METRICS='1';
  assert.equal(submit('private'),400);
  assert.equal(submit('error'),204);
  assert.equal(log.mock.callCount(),1);
  assert.deepEqual(JSON.parse(log.mock.calls[0].arguments[0]),{metric:'previous_flutter_session',result:'error'});
});
