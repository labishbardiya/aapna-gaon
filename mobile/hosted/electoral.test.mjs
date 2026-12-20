import {test} from 'node:test';
import assert from 'node:assert/strict';
import {electoral, lookupKey} from '../server/electoral.mjs';
import {randomBytes} from 'node:crypto';

test('electoral lookup binds full spelling, ward and house, suppresses collisions',async()=>{
  process.env.GAON_ROLL_KEY=randomBytes(32).toString('hex');
  process.env.RECEIPT_SECRET=randomBytes(32).toString('hex');
  assert.equal(lookupKey(1,'राम सिंह','house',12),lookupKey(1,'Ram Singh','house',12));
  const expected=lookupKey(1,'दीपा शर्मा','house',12);
  const record={serial:7,image:'png',private:true};
  let count=1;
  const db={async query(sql,args){
    if(sql.includes('mobile_limits'))return {rowCount:1};
    return {rows:args[0]===expected?Array(count).fill(record):[]};
  }};
  const search=overrides=>electoral(db,{ward:1,name:'Deepa Sharma',kind:'house',number:12,...overrides},'app','net');
  assert.deepEqual(await search({}),{matched:true,serial:7,image:'png'});
  for(const q of [{ward:2},{name:'Deepa'},{number:13},{kind:'serial'}])
    assert.equal((await search(q)).matched,false);
  count=2;
  assert.deepEqual(await search({}),{matched:false,ambiguous:true});
  await assert.rejects(search({name:'%'}));
});

test('live lookup indexes partial, mixed and misspelled names',async()=>{
  const {nameIndex,voterName,variants}=await import('../server/electoral.mjs');
  const index=nameIndex(['रमेश शर्मा']);
  for(const word of ['Ram','रमेश','Ramesh शर्मा','Sharma'])
    assert.ok(index.keys.includes(voterName(word)));
  assert.ok(variants(voterName('Ramesh Sherma')).some(k=>index.variants.includes(k)));
  let reads=0;
  const db={async query(sql,args){
    if(sql.includes('mobile_limits'))return {rowCount:1};
    reads++;
    assert.match(sql,/limit 8/);
    assert.equal(args[2],2);
    assert.equal(args[3],7);
    assert.notEqual(args[4],42);
    return {rows:[]};
  }};
  await electoral(db,{mode:'suggest',name:'Ram',ward:2,serial:7,house:42},'app','net');
  assert.equal(reads,1);
});
