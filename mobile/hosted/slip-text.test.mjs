import {test} from 'node:test';
import assert from 'node:assert/strict';
import {slipText} from './ops/slip-text.mjs';

test('slip transcript preserves exact text and excludes unrelated metadata',()=>{
  assert.deepEqual(slipText({epic:'crop',epicText:'ABC0000123',house:'crop',houseText:'001',age:40}),
    {epicText:'ABC0000123',houseText:'001'});
  assert.deepEqual(slipText({relation:'crop'}),{});
  assert.throws(()=>slipText({houseText:'1'}));
  assert.throws(()=>slipText({relation:'crop',relationText:'राम'}));
  assert.throws(()=>slipText({epic:'crop',epicText:'ABC123'}));
});
