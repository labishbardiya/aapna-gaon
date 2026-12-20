import { createHash, randomUUID } from 'node:crypto';
import { StorageClient } from '@supabase/storage-js';
const sha = bytes=>createHash('sha256').update(bytes).digest('hex');
const bucket='gaon-private-images';

async function neonStore(env) {
  const endpoint=env.AWS_ENDPOINT_URL_S3;
  if (!/^https:\/\/[a-z0-9.-]+\.storage\.[a-z0-9.-]+\.aws\.neon\.tech\/?$/.test(endpoint) ||
      !env.AWS_REGION || !env.AWS_ACCESS_KEY_ID || !env.AWS_SECRET_ACCESS_KEY)
    throw Error('Missing Neon storage configuration');
  const {S3}=await import('@aws-sdk/client-s3');
  const s3=new S3({
    endpoint,region:env.AWS_REGION,forcePathStyle:true,requestChecksumCalculation:'WHEN_REQUIRED',
    credentials:{accessKeyId:env.AWS_ACCESS_KEY_ID,secretAccessKey:env.AWS_SECRET_ACCESS_KEY},
  });
  const options=()=>({abortSignal:AbortSignal.timeout(6000)});
  const {PublicAccessBlockConfiguration:policy}=await s3.getPublicAccessBlock({Bucket:bucket},options());
  if (!['BlockPublicAcls','IgnorePublicAcls','BlockPublicPolicy','RestrictPublicBuckets'].every(k=>policy?.[k]===true))
    throw Error('Private bucket required');
  return {
    async upload(Key,Body) {
      await s3.putObject({Bucket:bucket,Key,Body,ContentType:'image/jpeg',IfNoneMatch:'*'},options());
      return {};
    },
    async download(Key) {
      const {Body,ContentLength}=await s3.getObject({Bucket:bucket,Key},options());
      if (!Number.isSafeInteger(ContentLength) || ContentLength>350000) {
        Body.destroy();
        throw Error('Image too large');
      }
      return {data:new Blob([await Body.transformToByteArray()])};
    },
    async remove([Key]) {
      await s3.deleteObject({Bucket:bucket,Key},options());
      return {};
    },
  };
}

export async function privateStore(client) {
  if (!client && process.env.GAON_STORAGE_PROVIDER==='neon') return neonStore(process.env);
  if (!client) {
    const {GAON_STORAGE_ORIGIN:origin,GAON_STORAGE_TOKEN:token}=process.env;
    if (!/^https:\/\/[a-z0-9]+\.supabase\.co$/.test(origin) || !token) throw Error('Missing storage configuration');
    client=new StorageClient(origin+'/storage/v1',{apikey:token,Authorization:'Bearer '+token},
      (url,options)=>fetch(url,{...options,redirect:'error',signal:AbortSignal.timeout(6000)}));
  }
  const {data,error}=await client.getBucket(bucket);
  if (error || data?.public!==false || data.id!==bucket) throw Error('Private bucket required');
  return client.from(bucket);
}

export async function verifiedBytes(store,key) {
  if(!/^[0-9a-f-]{36}\/[0-9a-f]{64}\.jpg$/.test(key)) throw Error('Invalid object path');
  const {data,error}=await store.download(key);
  if(error || !data || data.size>350000) throw Error('Image unavailable');
  const bytes=Buffer.from(await data.arrayBuffer());
  if(!key.endsWith('/'+sha(bytes)+'.jpg')) throw Error('Image integrity failure');
  return bytes;
}

// The caller must first authorize access with the existing report or board query.
export async function imageBytes(row, open=privateStore) {
  if (row.image_key && (row.image==null || process.env.GAON_IMAGE_READS==='1'))
    return verifiedBytes(await open(),row.image_key);
  return row.image;
}

// One locked row at a time. No resident identifiers in object names.
export async function migrateOne(db, store) {
  const pending=await db.query('select path from mysociety.image_cleanup limit 1 for update skip locked');
  if (pending.rowCount) {
    const path=pending.rows[0].path;
    if ((await store.remove([path])).error) throw Error('Cleanup failed');
    await db.query('delete from mysociety.image_cleanup where path=$1',[path]);
    return true;
  }
  for (const [table,id] of [['report_photos','report_id'],['resolution_evidence','report_id'],['community_board','id']]) {
    const {rows:[row]}=await db.query(`select ${id} id,image from mysociety.${table}
      where image_key is null and image is not null limit 1 for update skip locked`);
    if (!row) continue;
    const path=randomUUID()+'/'+sha(row.image)+'.jpg';
    const result=await store.upload(path,row.image,{contentType:'image/jpeg',upsert:false});
    if (result.error) throw Error('Upload failed');
    try {
      await verifiedBytes(store,path);
      await db.query(`update mysociety.${table} set image_key=$1 where ${id}=$2`,[path,row.id]);
    } catch(error) {
      await store.remove([path]);
      throw error;
    }
    return true;
  }
  return false;
}

// Run after authenticated scheduler ticks. Keep storage I/O off the alert path.
export async function syncImages(pool, open = privateStore) {
  const started = Date.now();
  const {rows:[work]} = await pool.query(`select
    exists(select from mysociety.image_cleanup) or
    exists(select from mysociety.report_photos where image_key is null and image is not null) or
    exists(select from mysociety.resolution_evidence where image_key is null and image is not null) or
    exists(select from mysociety.community_board where image_key is null and image is not null) as pending`);
  if (!work.pending) return;
  const store = await open();
  for (let i=0; i<10 && Date.now()-started<10000; i++) {
    const db = await pool.connect();
    try {
      await db.query('begin');
      const changed = await migrateOne(db,store);
      await db.query('commit');
      if (!changed) break;
    } catch (error) {
      await db.query('rollback');
      throw error;
    } finally {
      db.release();
    }
  }
}
