// Trusted operator only. Never publish image data, object paths, or Azure tokens.
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';
import pg from 'pg';
import {privateStore,verifiedBytes} from '../../server/images.mjs';
import {audit,inventory} from './image-audit.mjs';

const digest=bytes=>createHash('sha256').update(bytes).digest('hex');
const tables=['report_photos','resolution_evidence','community_board'];

export async function processImage(db,table,key,mode,primary,archive) {
  if(!tables.includes(table) || !/^[0-9a-f-]{36}\/[0-9a-f]{64}\.jpg$/.test(key))
    throw Error('Invalid reference');
  const ref='gaon_trial_01.'+table;
  if(mode==='restore'){
    // Recover even if primary object storage is unavailable. The trigger
    // invalidates the old key. Normal image sync will create a fresh copy.
    const restored=await verifiedBytes(archive,key);
    return (await db.query('update '+ref+' set image=$1 where image_key=$2 and image is null',
      [restored,key])).rowCount;
  }
  if(!['archive','retire'].includes(mode))throw Error('Invalid mode');
  const bytes=await verifiedBytes(primary,key);
  if(mode==='archive')await archive.save(key,bytes);
  const restored=await verifiedBytes(archive,key);
  if(!restored.equals(bytes))throw Error('Recovery mismatch');
  if(mode==='archive')return 1;
  await db.query('begin');
  try{
    await db.query("select set_config('gaon.retire_verified_key',$1,true)",[key]);
    const result=await db.query('update '+ref+
      ' set image=null where image_key=$1 and image=$2 returning image_key',[key,restored]);
    if(result.rowCount>1 || result.rows.some(r=>r.image_key!==key))throw Error('Unsafe transition');
    await db.query('commit');
    return result.rowCount;
  }catch(error){await db.query('rollback');throw error;}
}

function azureArchive(){
  const token=execFileSync('az',['account','get-access-token','--resource','https://storage.azure.com/',
    '--query','accessToken','-o','tsv'],{encoding:'utf8'}).trim();
  const recipient=process.env.RECIPIENT;
  if(!process.env.GNUPGHOME || !/^[A-F0-9]{40}$/.test(recipient))throw Error('Key required');
  const gpg=(args,input)=>execFileSync('gpg',['--batch','--no-tty',...args],
    {input,stdio:['pipe','pipe','ignore'],timeout:30000,maxBuffer:500000});
  const request=(key,method,body)=>fetch(
    'https://gaonbackup2291.blob.core.windows.net/photo-recovery/images-v1/'+digest(key)+'.gpg',{
      method,body,redirect:'error',signal:AbortSignal.timeout(30000),
      headers:{authorization:'Bearer '+token,'x-ms-version':'2023-11-03','x-ms-date':new Date().toUTCString(),
        ...(body?{'If-None-Match':'*','x-ms-blob-type':'BlockBlob'}:{})}});
  return {
    async save(key,bytes){
      const cipher=gpg(['--trust-model','always','--recipient',recipient,'--encrypt'],bytes);
      const r=await request(key,'PUT',cipher);
      await r.body?.cancel();
      if(![201,409,412].includes(r.status))throw Error('Backup upload failed '+r.status);
    },
    async download(key){
      const r=await request(key,'GET');
      if(!r.ok || Number(r.headers.get('content-length'))>500000)throw Error('Backup unavailable');
      return {data:new Blob([gpg(['--decrypt'],Buffer.from(await r.arrayBuffer()))])};
    },
  };
}

async function listObjects(){
  const {S3}=await import('@aws-sdk/client-s3');
  const client=new S3({endpoint:process.env.AWS_ENDPOINT_URL_S3,forcePathStyle:true});
  async function* pages(){
    let token;
    do{
      const page=await client.listObjectsV2({Bucket:'gaon-private-images',ContinuationToken:token});
      for(const object of page.Contents??[])yield object.Key;
      token=page.NextContinuationToken;
      if(page.IsTruncated && !token)throw Error('Incomplete listing');
    }while(token);
  }
  return inventory(pages());
}

if(import.meta.main){
  const mode=process.argv[2];
  const url=new URL(process.env.DATABASE_URL);
  url.search='';
  const db=new pg.Client({connectionString:url.href,ssl:{rejectUnauthorized:true},connectionTimeoutMillis:10000});
  try{
    if(process.env.GAON_TARGET!=='production' || process.env.GAON_STORAGE_PROVIDER!=='neon' ||
      !['archive','restore','retire'].includes(mode) ||
      (mode!=='archive' && process.env.GAON_IMAGE_CHANGE!==mode))throw Error('Explicit mode required');
    await db.connect();
    const {rows:[binding]}=await db.query('select name from gaon_trial_01.deployment');
    if(!binding?.name.endsWith('/production/prj_bDONLcvQaBIyRGYzawMGJCgRnia8'))throw Error('Wrong database');
    const store=mode==='restore'?null:await privateStore();
    if(store){
      const stats=await audit(db,async key=>Buffer.from(digest(await verifiedBytes(store,key)),'hex'),await listObjects());
      console.log(stats);
      if(stats.cleanup || stats.failed || stats.unreferenced || stats.missing || stats.pending)
        throw Error('Inventory mismatch');
    }
    const archive=azureArchive();
    let verified=0;
    for(const table of tables){
      const {rows}=await db.query('select image_key from gaon_trial_01.'+table+
        ' where image_key is not null'+(mode==='restore'?' and image is null':''));
      for(const {image_key:key} of rows)verified+=await processImage(db,table,key,mode,store,archive);
    }
    console.log(mode,verified);
  }catch(e){
    console.error('Image operation failed',e.code??e.name);
    process.exitCode=1;
  }finally{await db.end();}
}
