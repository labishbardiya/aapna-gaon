import { test } from 'node:test';
import assert from 'node:assert/strict';
import { upstreamOrigin, allowDelivery } from './gateway/lib/environment.mjs';

test('isolate API origins and permit live messages only from the public production gateway', () => {
  const gateway = {VERCEL_ENV:'production', VERCEL_PROJECT_ID:'prj_JUwOc9QH8FxfdySV6zO6K4wWvQFb'};
  assert.equal(allowDelivery(gateway), true);
  assert.equal(allowDelivery({...gateway,GAON_TARGET:'staging'}), false);
  assert.equal(allowDelivery({...gateway,VERCEL_PROJECT_ID:'other'}), false);
  assert.equal(allowDelivery({...gateway,VERCEL_ENV:'preview'}), false);
  assert.throws(()=>upstreamOrigin({GAON_TARGET:'https://example.org'}));
  assert.throws(()=>upstreamOrigin({VERCEL_ENV:'preview',GAON_TARGET:'production'}));
  assert.equal(new Set(['production','staging','pilot'].map(GAON_TARGET=>upstreamOrigin({GAON_TARGET}))).size,3);
});

test('a staging request cannot run on production and staging denies uncredentialed requests',async()=>{
  const {stageAccess}=await import('./gateway/lib/environment.mjs');
  const env={GAON_TARGET:'staging',GAON_TEST_SECRET:'b'.repeat(64)};
  const headers={'x-gaon-test':env.GAON_TEST_SECRET};
  assert.equal(stageAccess(headers,env),true);
  assert.equal(stageAccess({},env),false);
  assert.equal(stageAccess({},{GAON_TARGET:'staging'}),false);
  assert.equal(stageAccess(headers,{GAON_TARGET:'production'}),false);
  assert.equal(stageAccess({},{}),true);
});
