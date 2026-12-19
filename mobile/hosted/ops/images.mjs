import pg from 'pg';
import { migrateOne, privateStore } from '../../server/images.mjs';
if (!process.env.DATABASE_URL || process.env.GAON_COPY_IMAGES!=='yes') throw Error('Configure the dedicated database and opt in');
const store=await privateStore();
const db=new pg.Client({connectionString:process.env.DATABASE_URL});
await db.connect();
try {
  for(let i=0;i<100;i++){
    await db.query('begin');
    const scoped={query:(sql,args)=>db.query(sql.replaceAll('mysociety.','gaon_trial_01.'),args)};
    const changed=await migrateOne(scoped,store);
    await db.query('commit');
    if(!changed)break;
  }
} catch {
  await db.query('rollback');
  console.error('Private image migration stopped');
  process.exitCode=1;
} finally { await db.end(); }
