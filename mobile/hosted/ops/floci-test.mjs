// Synthetic S3 operations only. No provider credentials or configurable endpoint.
import {S3} from '@aws-sdk/client-s3';
import {randomUUID,createHash} from 'node:crypto';
import assert from 'node:assert/strict';
import {verifiedBytes} from '../../server/images.mjs';

const s3=new S3({region:'us-east-1',endpoint:'http://127.0.0.1:4566',forcePathStyle:true,
  maxAttempts:1,credentials:{accessKeyId:'fixture',secretAccessKey:'fixture'}});
const Bucket='gaon-test-'+randomUUID();
const bytes=Buffer.from('fictional photo payload');
const Key=randomUUID()+'/'+createHash('sha256').update(bytes).digest('hex')+'.jpg';
const source={async download(key){
  const result=await s3.getObject({Bucket,Key:key});
  return {data:new Blob([await result.Body.transformToByteArray()])};
}};
await s3.createBucket({Bucket});
try{
  await s3.putObject({Bucket,Key,Body:bytes});
  assert.deepEqual(await verifiedBytes(source,Key),bytes);
  await s3.putObject({Bucket,Key,Body:Buffer.from('corrupt')});
  await assert.rejects(verifiedBytes(source,Key),/integrity/);
}finally{
  await s3.deleteObject({Bucket,Key});
  await s3.deleteBucket({Bucket});
  s3.destroy();
}
console.log('Synthetic S3 read, integrity check and cleanup passed');
