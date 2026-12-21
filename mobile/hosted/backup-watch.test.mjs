import test from 'node:test';
import assert from 'node:assert/strict';
import {coverage,scheduledWatch} from './ops/backup-watch.mjs';

const current={location:'test',identity:{type:'SystemAssigned'},properties:{state:'Enabled',definition:{
  triggers:{Hourly:{recurrence:{frequency:'Hour',interval:1}}},
  actions:{
    Executions:{inputs:{uri:'/jobs/gaon-daily/executions?api-version=test'}},
    Healthy:{type:'Query',inputs:{where:"@greater(ticks(item()?['endTime']),ticks(addHours(utcNow(),-25)))"}},
    Fresh:{expression:"@empty(body('Healthy'))",actions:{Alert:{inputs:{runError:{}}}}}
  }
}}};
test('retain freshness and check the expected scheduled execution before reporting success',()=>{
  const {actions}=scheduledWatch(current).properties.definition;
  assert.deepEqual(actions.Healthy,current.properties.definition.actions.Healthy);
  assert.deepEqual(actions.Fresh.runAfter,{Scheduled:['Succeeded']});
  assert.equal(actions.Fresh.expression,"@empty(body('Scheduled'))");
  assert.equal(actions.Scheduled.inputs.from,"@body('Healthy')");
  assert.match(actions.Slot.inputs,/addHours\(utcNow\(\),-3\)/);
  assert.match(actions.Slot.inputs,/T02:15:00Z/);
  assert.match(actions.Scheduled.inputs.where,/gaon-daily-.*600000000/);
  assert.throws(()=>scheduledWatch(scheduledWatch(current)),/Unexpected/);
});

test('manual recovery cannot mask a missed schedule across the UTC grace period',()=>{
  const run=(suffix,endTime,status='Succeeded')=>({
    name:'gaon-daily-'+suffix,properties:{endTime,status}
  });
  const previous=run('29962215','2026-12-20T02:17:00Z');
  const manual=run('manual','2026-12-21T02:30:00Z');
  const failed=run('29963655',undefined,'Failed');
  const healthy=run('29963655','2026-12-21T02:17:00Z');
  const check=(time,...jobs)=>coverage(jobs,Date.parse('2026-12-21T'+time+'Z')).ok;
  assert.equal(check('00:01',previous),true);
  assert.equal(check('02:59',previous,manual),true);
  assert.equal(check('03:00',previous,manual),false);
  assert.equal(check('03:05',failed,manual),false);
  assert.equal(check('03:05',healthy),true);
  assert.equal(check('03:05',run('29963655','2026-12-20T02:04:00Z')),false);
});
