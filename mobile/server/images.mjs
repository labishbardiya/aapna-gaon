import { createHash, randomUUID } from 'node:crypto';
import { StorageClient } from '@supabase/storage-js';
const sha = bytes=>createHash('sha256').update(bytes).digest('hex');
const bucket='gaon-private-images';

export async function privateStore(client) {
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
export async function imageBytes(row) {
  if (process.env.GAON_IMAGE_READS==='1' && row.image_key)
    return verifiedBytes(await privateStore(),row.image_key);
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
