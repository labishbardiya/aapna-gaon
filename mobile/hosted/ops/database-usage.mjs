// Executed by the local operator's linked project. Only aggregate numbers leave this process.
import {createRequire} from 'node:module';
const pg=createRequire(process.argv[2])('pg');
const url=new URL(process.env.DATABASE_URL);
url.search='';
const client=new pg.Client({connectionString:url.href,ssl:{rejectUnauthorized:true},connectionTimeoutMillis:8000});
try{
  await client.connect();
  await client.query('begin read only');
  const {rows:[data]}=await client.query(`select pg_database_size(current_database())::float8 as bytes,
    extract(epoch from (now()-greatest(pg_postmaster_start_time(),date_trunc('month',now(),'UTC'))))::float8 as seconds
    from gaon_trial_01.deployment where name like '%/production/prj_bDONLcvQaBIyRGYzawMGJCgRnia8'`);
  if(!data)throw Error('Unexpected deployment');
  console.log(JSON.stringify(data));
}catch{process.exitCode=1}finally{await client.end()}
