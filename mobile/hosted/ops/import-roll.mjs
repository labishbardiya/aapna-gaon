import {lookupKey,voterName,nameIndex} from '../../server/electoral.mjs';
import {readFileSync} from 'node:fs';
import pg from 'pg';

// Run locally. Never send roll input to GitHub, the build system or public assets.
async function importRoll(db, records) {
  const {rows:target}=await db.query('select name from gaon_trial_01.deployment');
  if(target.length!==1 || !target[0].name.endsWith('/production/prj_bDONLcvQaBIyRGYzawMGJCgRnia8'))
    throw Error('Wrong roll target');
  const expected=[213,299,400,496,253,260,231,235,224];
  const seen=new Set(), keys=[], index=[];
    for(const {ward,serial,names,house,image} of records) {
      const id=ward+'/'+serial;
      if(!Number.isInteger(ward)||ward<1||ward>9||!Number.isInteger(serial)||serial<1||
        seen.has(id)||!image.startsWith('iVBOR')||image.length>10000||!names.length||
        names.some(name=>!voterName(name))) throw Error('Invalid record');
      seen.add(id);
      expected[ward-1]--;
      index.push({token:lookupKey(ward,names[0],'serial',serial),ward,serial,label:names[0],
        ...nameIndex(names),house_key:house===null?null:lookupKey(0,'','house',Number(house))});
      const lookups=new Set();
      for(const name of names) {
        lookups.add(lookupKey(ward,name,'serial',serial));
        if(house!==null) {
          if(!/^[0-9]+$/.test(house)) throw Error('Invalid house');
          lookups.add(lookupKey(ward,name,'house',Number(house)));
        }
      }
      for(const lookup of lookups)keys.push({lookup,ward,serial,image});
    }
  if(expected.some(n=>n!==0)) throw Error('Ward totals differ');
  await db.query('delete from gaon_trial_01.voter_names where token in (select lookup from gaon_trial_01.electoral_slips)');
  await db.query('delete from gaon_trial_01.electoral_slips');
  for(let i=0;i<keys.length;i+=100)
    await db.query('insert into gaon_trial_01.electoral_slips select * from json_populate_recordset(null::gaon_trial_01.electoral_slips,$1)',[JSON.stringify(keys.slice(i,i+100))]);
  const {rows}=await db.query('select count(distinct (ward,serial))::int n from gaon_trial_01.electoral_slips');
  if(rows[0].n!==2611)throw Error('Roll incomplete');
  for(let i=0;i<index.length;i+=100)
    await db.query('insert into gaon_trial_01.voter_names select * from json_populate_recordset(null::gaon_trial_01.voter_names,$1)',[JSON.stringify(index.slice(i,i+100))]);
  const joined=await db.query('select count(*)::int n from gaon_trial_01.voter_names n join gaon_trial_01.electoral_slips s on s.lookup=n.token and s.ward=n.ward and s.serial=n.serial');
  if(joined.rows[0].n!==2611)throw Error('Index incomplete');
  console.log('Roll verified:',rows[0].n);
}

const url=new URL(process.env.DATABASE_URL);
for(const k of ['sslmode','sslcert','sslkey','sslrootcert']) url.searchParams.delete(k);
const db=new pg.Client({connectionString:url.toString(),ssl:{rejectUnauthorized:true},connectionTimeoutMillis:10000});
try {
  await db.connect();
  await db.query('begin');
  await db.query(readFileSync(new URL('../../../supabase/migrations/202612200001_electoral.sql',import.meta.url),'utf8').replaceAll('mysociety.','gaon_trial_01.'));
  await db.query(readFileSync(new URL('../../../supabase/migrations/202612200002_voter_names.sql',import.meta.url),'utf8').replaceAll('mysociety.','gaon_trial_01.'));
  await importRoll(db,JSON.parse(readFileSync(process.argv[2],'utf8')));
  await db.query(process.argv[3]==='--commit'?'commit':'rollback');
} catch (e) {
  console.error('Import failed', e.code||e.name);
  process.exitCode=1;
} finally {await db.end()}
