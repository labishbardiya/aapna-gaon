// Run against the isolated staging branch, never with resident photos.
import assert from 'node:assert/strict';
import {createHash,randomUUID} from 'node:crypto';
import sharp from 'sharp';
import {privateStore,verifiedBytes} from '../../server/images.mjs';

assert.equal(process.env.GAON_TARGET,'staging');
assert.equal(process.env.GAON_STORAGE_PROVIDER,'neon');
const store=await privateStore();
const bytes=await sharp({create:{width:4,height:4,channels:3,background:'blue'}}).jpeg().toBuffer();
const key=randomUUID()+'/'+createHash('sha256').update(bytes).digest('hex')+'.jpg';
const url=new URL('/gaon-private-images/',process.env.AWS_ENDPOINT_URL_S3);
const denied=async path=>{
  const res=await fetch(new URL(path,url),{redirect:'error',signal:AbortSignal.timeout(6000)});
  await res.body?.cancel();
  assert.equal(res.status,403);
};
await denied('?list-type=2');
await store.upload(key,bytes);
try {
  assert.deepEqual(await verifiedBytes(store,key),bytes);
  await denied(key);
} finally {
  await store.remove([key]);
}
await assert.rejects(store.download(key),e=>e.$metadata?.httpStatusCode===404);
console.log('Verified private list, read, image digest and removal');
