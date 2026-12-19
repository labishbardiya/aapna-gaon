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
