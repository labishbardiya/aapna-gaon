import {test} from 'node:test';
import assert from 'node:assert/strict';
import {requireBuild,requirePublished,requireRollback} from './ops/release-checks.mjs';
test('require CI for the exact commit and matching published APK digests',()=>{
  const manifest={versionCode:13,version:'0.5.1',sha256:'d'.repeat(64)};
  const asset={name:'Aapna-Gaon-0.5.1.apk',state:'uploaded',digest:'sha256:'+manifest.sha256};
  const release={tag_name:'v0.5.1',draft:false,assets:[asset]};
  const passed=[{headSha:'abc',conclusion:'success'}];
  const checked=[];
  requireBuild(workflow=>{checked.push(workflow);return passed;},'abc');
  assert.deepEqual(checked,['ci.yml','defense.yml']);
  for(const workflow of checked){
    for (const bad of [[],[{headSha:'def',conclusion:'success'}],
      [{headSha:'abc',conclusion:'failure'},...passed],[{headSha:'abc',conclusion:null}]])
      assert.throws(()=>requireBuild(name=>name===workflow?bad:passed,'abc'));
  }
  requirePublished(manifest,release,manifest);
  for(const sha256 of [undefined,'','c'.repeat(64)])
    assert.throws(()=>requirePublished({...manifest,sha256},release,manifest));
  for(const patch of [{draft:true},{tag_name:'v0.5.0'},{assets:[]},{assets:[asset,asset]},
      {assets:[{...asset,digest:null}]},{assets:[{...asset,state:'new'}]}])
    assert.throws(()=>requirePublished(manifest,{...release,...patch},manifest));
});

test('rollback requires a distinct, older signed bundle',()=>{
  const before={versionCode:4,version:'0.4.0',sha256:'a'.repeat(64)};
  const after={versionCode:5,version:'0.5.0',sha256:'b'.repeat(64)};
  requireRollback(before,after);
  assert.throws(()=>requireRollback(after,before));
  for (const patch of [{versionCode:4},{versionCode:5.5},{version:before.version},{sha256:before.sha256}])
    assert.throws(()=>requireRollback(before,{...after,...patch}));
});
