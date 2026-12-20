import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';

export function assetURL(version) {
  assert.match(version,/^\d+\.\d+\.\d+$/);
  return 'https://github.com/labishbardiya/aapna-gaon/releases/download/v'+version+'/Aapna-Gaon-'+version+'.apk';
}

export function redirectFor(version) {
  return {source:'/Gaon-Preview.apk',destination:assetURL(version),permanent:false};
}

export async function checkDownload(base,manifest,request=fetch) {
  const url=assetURL(manifest.version);
  if(base){
    const response=await request(new URL('/Gaon-Preview.apk',base),{redirect:'manual',signal:AbortSignal.timeout(15000)});
    await response.body?.cancel();
    assert.equal(response.status,307);
    assert.equal(response.headers.get('location'),url);
  }
  const response=await request(url,{redirect:'follow',signal:AbortSignal.timeout(90000)});
  assert.equal(response.status,200);
  const hash=createHash('sha256');
  for await (const chunk of response.body) hash.update(chunk);
  assert.equal(hash.digest('hex'),manifest.sha256,'Unexpected GitHub release bytes');
}
