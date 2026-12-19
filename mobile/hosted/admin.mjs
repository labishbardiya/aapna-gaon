// Operator-only provisioning. The private credential never enters command arguments.
import { readFileSync, statSync } from 'node:fs';
import { createHash } from 'node:crypto';
import pg from 'pg';
import { z } from 'zod';
import { verifyDatabase } from './backend/isolation.mjs';

const [mode, id, file] = process.argv.slice(2);
if (!process.env.DATABASE_URL || !['create','rotate','revoke'].includes(mode) ||
    !z.uuidv4().safeParse(id).success || id.toLowerCase()==='a307d15d-0836-4ed7-a266-b903d96d01c5')
  throw Error('Use create, rotate or revoke with a separate administrator UUID');
let digest;
if (mode !== 'revoke') {
  if (statSync(file).mode & 0o077) throw Error('Use a private owner.mjs credential file');
  const password = readFileSync(file,'utf8').trim();
  if (!/^[A-HJ-NP-Z2-9]{26}$/.test(password)) throw Error('Invalid credential');
  digest = createHash('sha256').update('owner-v1:'+password).digest('hex');
}
const db = new pg.Client({connectionString:process.env.DATABASE_URL,connectionTimeoutMillis:5000});
try {
  await db.connect();
  await verifyDatabase(db);
  await db.query('begin');
  if (mode==='create') {
    await db.query('insert into gaon_trial_01.staff_members(user_id,is_admin) values($1,true)',[id]);
  } else {
    const row=await db.query('select user_id from gaon_trial_01.staff_members where user_id=$1 and is_admin for update',[id]);
    if (!row.rowCount) throw Error('Unknown administrator');
  }
  if (mode==='revoke') {
    await db.query('update gaon_trial_01.staff_members set is_admin=false where user_id=$1',[id]);
    await db.query('delete from gaon_trial_01.owner_login where user_id=$1',[id]);
  } else {
    await db.query(`insert into gaon_trial_01.owner_login(user_id,key_hash) values($1,$2)
      on conflict(user_id) do update set key_hash=excluded.key_hash`,[id,digest]);
  }
  await db.query('delete from gaon_trial_01.mobile_sessions where user_id=$1',[id]);
  await db.query('delete from gaon_trial_01.access_codes where user_id=$1',[id]);
  await db.query('commit');
} catch {
  await db.query('rollback').catch(()=>{});
  console.error('Admin change failed. Check the target, identity and uniqueness of the credential.');
  process.exitCode=1;
} finally {
  await db.end();
}
