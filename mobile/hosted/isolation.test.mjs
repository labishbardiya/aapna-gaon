import {test} from 'node:test';
import assert from 'node:assert/strict';
import {binding,bindDatabase} from './backend/isolation.mjs';
import {allowDelivery} from './gateway/lib/environment.mjs';

test('two isolated villages reject cross-binding and cannot use pilot push',async()=>{
  function database(){
    let name;
    return {query:async(sql,args)=>{
      if(sql.startsWith('insert'))name??=args[0];
      return {rows:[{name}]};
    }};
  }
  const a={GAON_VILLAGE:'alpha',GAON_TARGET:'production',VERCEL_PROJECT_ID:'prj_alpha',GAON_GATEWAY_SECRET:'a'.repeat(64)};
  const b={...a,GAON_VILLAGE:'beta',VERCEL_PROJECT_ID:'prj_beta',GAON_GATEWAY_SECRET:'b'.repeat(64)};
  const one=database(),two=database();
  await bindDatabase(one,a);
  await bindDatabase(two,b);
  await bindDatabase(one,a);
  await assert.rejects(bindDatabase(two,a));
  await assert.rejects(bindDatabase(one,b));
  await assert.rejects(bindDatabase(one,{...a,GAON_TARGET:'staging'}));
  assert.throws(()=>binding({...a,GAON_GATEWAY_SECRET:''}));
  assert.throws(()=>binding({...b,VERCEL_ENV:'preview'}));
  assert.equal(allowDelivery({...a,VERCEL_ENV:'production'}),false);
  assert.equal(allowDelivery({...b,VERCEL_ENV:'production'}),false);
});

test('runtime binding checks are read only and reject absent or foreign deployments',async()=>{
  const {verifyDatabase}=await import('./backend/isolation.mjs');
  const env={GAON_VILLAGE:'alpha',GAON_TARGET:'production',VERCEL_PROJECT_ID:'prj_alpha',
    GAON_GATEWAY_SECRET:'a'.repeat(64)};
  const db=rows=>({async query(sql){
    assert.equal(sql,'select name from gaon_trial_01.deployment');
    return {rows};
  }});
  const own={name:binding(env)};
  await verifyDatabase(db([own]),env);
  for(const rows of [[],[own,own],[{name:'alpha/staging/prj_alpha'}],[{name:'beta/production/prj_beta'}]])
    await assert.rejects(verifyDatabase(db(rows),env),/Unexpected deployment/);
});
