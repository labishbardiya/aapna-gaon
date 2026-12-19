import { test } from 'node:test';
import assert from 'node:assert/strict';
import { networkTag } from './gateway/lib/network.mjs';
import { publicLimit } from '../server/public-limits.mjs';
import { alertFor } from './gateway/lib/blood.mjs';

test('edge scopes are private, normalized and restricted to one address', () => {
  const tag = ip => networkTag(ip, 'fictional test key');
  assert.match(tag('192.0.2.1'), /^[a-f0-9]{64}$/);
  assert.equal(tag('192.0.2.1'), tag('::ffff:192.0.2.1'));
  assert.equal(tag('2001:db8::1'), tag('2001:db8:0:0:1::3'));
  assert.notEqual(tag('2001:db8::1'), tag('2001:db8:0:1::1'));
  assert.notEqual(tag('192.0.2.1'), networkTag('192.0.2.1', 'another test key'));
  for (const invalid of [undefined, '', '192.0.2.1, 192.0.2.2', 'abc', ['192.0.2.1']])
    assert.equal(tag(invalid), null);
});

test('shared network budgets isolate actions and recover after the window', async () => {
  let now = 0;
  const counts = new Map();
  async function consume(db, key, max, seconds) {
    const prev = db.get(key);
    const row = prev && prev.until > now ? prev : { count: 0, until: now + seconds };
    if (row.count >= max) throw Object.assign(Error('limited'), {httpStatus: 429});
    row.count++;
    db.set(key, row);
  }
  const use = (kind, id, scope = 'shared') => publicLimit(counts, consume, kind, scope, id);
  for (const [kind, max] of [['file',60],['support',240],['board',60],['need',12]]) {
    for (let i = 0; i < max; i++) await use(kind, 'resident' + i);
    await assert.rejects(use(kind, 'extra'), {httpStatus: 429});
    await use(kind, 'other', 'independent');
  }
  now = 61;
  await use('need', 'resident0');
  await use('need', 'resident0');
  await assert.rejects(use('need', 'resident0'), {httpStatus: 429});
  await use('need', 'resident1');
  now = 301;
  await use('need', 'resident0');
  const input = {action:'submitEntry', kind:'need', title:'A+', consent:true, publishGroup:true};
  assert.equal(alertFor(input, 429, {id:'a'.repeat(36)}), undefined);
});
