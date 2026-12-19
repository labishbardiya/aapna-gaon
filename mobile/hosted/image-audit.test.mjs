import {test} from 'node:test';
import assert from 'node:assert/strict';
import {audit,inventory} from './ops/image-audit.mjs';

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

test('inventory separates cleanup, missing and unreferenced files without printing keys',async()=>{
  const key=n=>'a'.repeat(36)+'/'+n.repeat(64)+'.jpg';
  await assert.rejects(inventory([key('1'),key('1')]));
  await assert.rejects(inventory(['invalid']));
  const digest=Buffer.from('fixture');
  const batches=[[{image_key:key('1'),digest}],[],[],[{image_key:key('4'),digest}],[]];
  const db={async query(sql){
    if(sql.startsWith('select count')) return {rows:[{total:1}]};
    if(sql.startsWith('select path')) return {rows:[{path:key('2')}]};
    if(sql.startsWith('fetch')) return {rows:batches.shift()};
  }};
  const keys=await inventory(['1','2','3'].map(key));
  assert.deepEqual(await audit(db,async()=>digest,keys),
    {verified:2,pending:0,failed:0,cleanup:1,missing:1,unreferenced:1});
});
