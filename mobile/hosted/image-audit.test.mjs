import {test} from 'node:test';
import assert from 'node:assert/strict';
import {audit} from './ops/image-audit.mjs';

test('private audit rejects missing copies, incorrect links and outstanding cleanup', async()=>{
  const digest = Buffer.from('sample');
  const batches = [
    [{image_key:'one',digest},{image_key:null,digest}], [],
    [{image_key:'two',digest}], [],
    [{image_key:'three',digest},{image_key:'four',digest:null}], [],
  ];
  const statements = [];
  const result = await audit({async query(sql){
    statements.push(sql);
    if (sql.startsWith('select count')) return {rows:[{total:'2'}]};
    if (sql.startsWith('fetch')) return {rows:batches.shift()};
  }}, async key=>{
    if (key==='two') throw Error('private payload');
    return key==='one' ? digest : Buffer.from('other');
  });
  assert.deepEqual(result,{verified:1,pending:1,failed:3,cleanup:2});
  assert.match(statements[0],/read only/);
  assert.equal(statements.at(-1),'rollback');
  assert.equal(batches.length,0);
});
