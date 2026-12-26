import {test} from 'node:test';
import assert from 'node:assert/strict';
import {clientSettings} from './gateway/build-push.mjs';

const fixture = Object.fromEntries(['android','ios','preview'].map(platform => [
  platform, {appId: '1:601102324416:' + (platform === 'ios' ? 'ios' : 'android') + ':abcd', apiKey: 'AIza' + 'x'.repeat(35)}
]));

test('publish only the public app fields', () => {
  const raw = {...fixture, extra: 'private', preview: {...fixture.preview, other: 'private'}};
  assert.deepEqual(clientSettings(JSON.stringify(raw)), fixture);
});

test('reject missing or mismatched clients', () => {
  for (const preview of [undefined, fixture.ios, {...fixture.preview, apiKey: ''}]) {
    assert.throws(() => clientSettings(JSON.stringify({...fixture, preview})), /Invalid/);
  }
});
