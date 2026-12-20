import assert from 'node:assert/strict';

export function requireBuild(runsFor, head) {
  for (const workflow of ['ci.yml','defense.yml']) {
    const [latest] = runsFor(workflow);
    assert.equal(latest?.headSha, head, 'Missing '+workflow+' for the selected commit');
    assert.equal(latest?.conclusion, 'success', workflow+' must pass first');
  }
}

export function requirePublished(current, release, expected) {
  const {versionCode,version,sha256} = expected;
  assert.equal(current.versionCode,versionCode);
  assert.equal(current.version,version);
  assert.match(sha256,/^[a-f0-9]{64}$/);
  assert.equal(current.sha256,sha256,'Missing or mismatched updater digest');
  assert.equal(release.tag_name,'v'+version);
  assert.equal(release.draft,false);
  const assets = release.assets.filter(a=>a.name==='Aapna-Gaon-'+version+'.apk');
  assert.equal(assets.length,1,'Expected exactly one versioned APK');
  assert.equal(assets[0].state,'uploaded');
  assert.equal(assets[0].digest,'sha256:'+sha256);
}

export function requireRollback(previous,candidate) {
  for (const bundle of [previous,candidate]) {
    assert.ok(Number.isSafeInteger(bundle.versionCode) && bundle.versionCode>0);
    assert.match(bundle.sha256,/^[a-f0-9]{64}$/);
  }
  assert.ok(candidate.versionCode>previous.versionCode,'Expected the older bundle first');
  assert.notEqual(candidate.version,previous.version,'Release tags must be distinct');
  assert.notEqual(candidate.sha256,previous.sha256,'Expected distinct APKs');
}
