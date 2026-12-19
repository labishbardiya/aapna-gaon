import {test} from 'node:test';
import assert from 'node:assert/strict';
import {report} from './ops/api-health.mjs';

const request={type:'invocation',data:{
  projectId:'prj_c4jY7iJFDSHVmYzWGHR1HZnaqKJ9',environment:'production',
  requestPath:'/api/v1',httpStatus:200,functionDurationMs:145,requestId:'private',
}};
const summary={type:'summary',recordsReturned:1,pagination:{hasMore:false},excludedIntervals:[]};
const check=(entries,target='staging')=>report(entries.map(x=>JSON.stringify(x)),target);

test('report only gateway aggregates, alert on slow calls and server errors',async()=>{
  assert.deepEqual(await check([request,summary]),{target:'staging',requests:1,failures:0,p95ms:145,status:'ok'});
  for(const delta of [{httpStatus:503},{functionDurationMs:1501}])
    assert.equal((await check([{...request,data:{...request.data,...delta}},summary])).status,'alert');
  assert.equal((await check([{...summary,recordsReturned:0}])).status,'idle');
});

test('partial windows and mixed deployments never report healthy',async()=>{
  await assert.rejects(check([request,summary],'pilot'));
  await assert.rejects(check([request]));
  await assert.rejects(check([request,{...summary,pagination:{hasMore:true}}]));
  await assert.rejects(check([request,{...summary,excludedIntervals:[{}]}]));
});
