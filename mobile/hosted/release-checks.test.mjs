import {test} from 'node:test';
import assert from 'node:assert/strict';
import {requireBuild,requirePublished} from './ops/release-checks.mjs';
test('require CI for the exact commit and matching published APK digests',()=>{
  const manifest={versionCode:13,version:'0.5.1',sha256:'d'.repeat(64)};
  const asset={name:'Aapna-Gaon-0.5.1.apk',state:'uploaded',digest:'sha256:'+manifest.sha256};
  const release={tag_name:'v0.5.1',draft:false,assets:[asset]};
  requireBuild([{headSha:'abc',conclusion:'success'}],'abc');
  assert.throws(()=>requireBuild([{headSha:'def',conclusion:'success'}],'abc'));
  assert.throws(()=>requireBuild([{headSha:'abc',conclusion:'failure'}],'abc'));
  requirePublished(manifest,release,manifest);
  for(const sha256 of [undefined,'','c'.repeat(64)])
    assert.throws(()=>requirePublished({...manifest,sha256},release,manifest));
  for(const patch of [{draft:true},{tag_name:'v0.5.0'},{assets:[]},{assets:[asset,asset]},
      {assets:[{...asset,digest:null}]},{assets:[{...asset,state:'new'}]}])
    assert.throws(()=>requirePublished(manifest,{...release,...patch},manifest));
});
