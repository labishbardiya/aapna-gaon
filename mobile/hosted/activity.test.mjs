import { test } from 'node:test';
import assert from 'node:assert/strict';
import { issueAlerts } from './gateway/lib/activity.mjs';
const topic = 'gi_' + 'a'.repeat(64);
const event = { ref:'AG-11', topics:[topic], action:'approve', note:'Private detail' };
test('only issue activity reaches its own topic, without free text', () => {
  for (const action of ['approve','reject','start','update','refer','merge','resolve','confirm','reopen']) {
    const [msg] = issueAlerts({...event,action});
    assert.equal(msg.topic,topic);
    assert.equal(msg.data.route,event.ref);
    assert.doesNotMatch(JSON.stringify(msg),/Private detail|gaon_blood/);
  }
  for (const invalid of [{action:'support'},{topics:['gaon_blood_v1']},{ref:'Private detail'}])
    assert.deepEqual(issueAlerts({...event,...invalid}),[]);
});
test('merge conditions deduplicate groups and use at most five per message', () => {
  const topics = Array.from('abcdef', c=>'gi_'+c.repeat(64));
  const msgs = issueAlerts({...event,topics:[...topics,topic]});
  assert.equal(msgs.length,2);
  assert.equal(msgs[0].condition.split(' || ').length,5);
  assert.equal(msgs[1].topic,topics[5]);
});
test('overlapping membership and disjoint recipients each match exactly one batch',()=>{
  const people=Array.from('abcdef012345', c=>'gi_'+c.repeat(64));
  const messages=issueAlerts({...event,topics:[...people,...people.slice(2,9)]});
  assert.equal(messages.length,3);
  for (const id of people) {
    const matches=messages.filter(m=>m.topic===id || m.condition?.includes("'"+id+"'"));
    assert.equal(matches.length,1);
  }
});
