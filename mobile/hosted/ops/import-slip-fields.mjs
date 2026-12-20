import {slipText} from './slip-text.mjs';
import {readFileSync} from 'node:fs';
import pg from 'pg';

// Run locally. Never send roll input to GitHub, the build system or public assets.
async function importRoll(db, records) {
  const {rows:target}=await db.query('select name from gaon_trial_01.deployment');
  if(target.length!==1 || !target[0].name.endsWith('/production/prj_bDONLcvQaBIyRGYzawMGJCgRnia8'))
    throw Error('Wrong roll target');
  if(records.length!==2611)throw Error('Unexpected count');
  const seen=new Set();
  for(const {ward,serial,relation,sex,house,epic} of records){
    const id=ward+'/'+serial;
    if(seen.has(id)||!relation||!sex||[relation,sex,house,epic].some(x=>x!==null&&
       (typeof x!=='string'||!x.startsWith('iVBOR')||x.length>10000)))throw Error('Invalid crop');
    seen.add(id);
  }
  const enriched=records.map(r=>({...r, transcript:slipText(r)}));
  let updated=0;
  for(let i=0;i<records.length;i+=200){
    const result=await db.query(
      `update gaon_trial_01.voter_names n
       set details=jsonb_build_object('relation',f.relation,'sex',f.sex,'house',f.house,'epic',f.epic),
           transcript=f.transcript
       from jsonb_to_recordset($1) f(ward int,serial int,relation text,sex text,house text,epic text,transcript jsonb)
       join gaon_trial_01.electoral_slips s using(ward,serial)
       where n.token=s.lookup and n.ward=f.ward and n.serial=f.serial`,
      [JSON.stringify(enriched.slice(i,i+200))]);
    updated+=result.rowCount;
  }
  if(updated!==2611)throw Error('Roll mismatch');
  console.log('Matched',updated);
}

const url=new URL(process.env.DATABASE_URL);
for(const k of ['sslmode','sslcert','sslkey','sslrootcert']) url.searchParams.delete(k);
const db=new pg.Client({connectionString:url.toString(),ssl:{rejectUnauthorized:true},connectionTimeoutMillis:10000});
try {
  await db.connect();
  await db.query('begin');
  await db.query(readFileSync(new URL('../../../supabase/migrations/202612200003_slip_fields.sql',import.meta.url),'utf8').replaceAll('mysociety.','gaon_trial_01.'));
  await db.query(readFileSync(new URL('../../../supabase/migrations/202612200005_slip_transcript.sql',import.meta.url),'utf8').replaceAll('mysociety.','gaon_trial_01.'));
  await importRoll(db,JSON.parse(readFileSync(process.argv[2],'utf8')));
  await db.query(process.argv[3]==='--commit'?'commit':'rollback');
} catch (e) {
  console.error('Import failed', e.code||e.name);
  process.exitCode=1;
} finally {await db.end()}
