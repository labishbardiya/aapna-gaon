import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {redirectFor,checkDownload} from './ops/delivery.mjs';

test('legacy URL always directs to the manifest version without caching a permanent redirect',async()=>{
  const read=p=>JSON.parse(readFileSync(new URL('./gateway/'+p,import.meta.url)));
  const version=read('public/preview.json').version;
  const route=redirectFor(version);
  assert.deepEqual(read('vercel.json').redirects,[route]);
  assert.throws(()=>redirectFor('../bad'));
  const manifest={version,sha256:createHash('sha256').update('fixture').digest('hex')};
  const serve=(url,{redirect})=>redirect==='manual'?Response.redirect(route.destination,307):new Response('fixture');
  await checkDownload('https://fixture.invalid',manifest,serve);
  await assert.rejects(checkDownload('https://fixture.invalid',manifest,()=>Response.redirect('https://other.invalid',307)));
  await assert.rejects(checkDownload(null,manifest,()=>new Response('corrupt')));
});
