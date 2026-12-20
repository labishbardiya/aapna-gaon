import {test} from 'node:test';
import assert from 'node:assert/strict';
import {evaluate,databaseMeters} from './ops/usage-watch.mjs';

test('quota bands escalate once and rearm after recovery, even across a missing sample',()=>{
  assert.equal(evaluate(databaseMeters({bytes:375000000,seconds:360*3600})).levels.compute_floor,90);
  assert.equal(evaluate(databaseMeters({bytes:375000000,seconds:360*3600})).levels.postgres_bytes,75);
  const prior=evaluate([]).levels;
  const sample=(used,state)=>evaluate([{metric:'edge_requests',limit:1000,used}],state);
  let last=prior;
  for(const [value,count] of [[499,0],[500,1],[700,0],[750,1],[900,1],[1100,0],[400,0],[910,1],[null,1],[null,0],[910,1]]){
    const {levels,alerts}=sample(value,last);
    assert.equal(alerts.length,count);
    if(value===null)assert.equal(levels.edge_requests,-1);
    last=levels;
  }
  assert.equal(evaluate(undefined).alerts.length,8);
});
