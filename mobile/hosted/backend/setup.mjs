import {bindDatabase} from './isolation.mjs';
import pg from 'pg';
import { readFileSync } from 'node:fs';
if (!process.env.DATABASE_URL || !(process.env.RECEIPT_SECRET?.length >= 32))
  throw Error('Configuration required');
const db = new pg.Client({ connectionString: process.env.DATABASE_URL, connectionTimeoutMillis: 10000 });
try {
  await db.connect();
  await db.query('begin');
  await db.query('select pg_advisory_xact_lock(637712201)');
  if (!(await db.query("select to_regnamespace('gaon_trial_01') as present")).rows[0].present)
    await db.query(readFileSync('trial.sql', 'utf8'));
  await bindDatabase(db,process.env);
  if (
    !(
      await db.query(
        "select 1 from information_schema.columns where table_schema='gaon_trial_01' and table_name='reports' and column_name='public_number'",
      )
    ).rowCount
  )
    await db.query(readFileSync('register.sql', 'utf8'));
  if (!(await db.query("select to_regclass('gaon_trial_01.community_board') present")).rows[0].present)
    await db.query(readFileSync('community.sql', 'utf8'));
  await db.query(readFileSync('images.sql','utf8'));
  await db.query(readFileSync('audit.sql','utf8'));
  await db.query(readFileSync('offers.sql','utf8'));
  await db.query(readFileSync('receipts.sql', 'utf8'));
  await db.query(readFileSync('outbox.sql', 'utf8'));
  await db.query(`create table if not exists gaon_trial_01.access_codes(code_hash text primary key, user_id uuid unique not null references gaon_trial_01.staff_members, expires_at timestamptz not null);
   revoke all on gaon_trial_01.access_codes from public;
   insert into gaon_trial_01.staff_members(user_id,is_admin) values ('a307d15d-0836-4ed7-a266-b903d96d01c5',true) on conflict do nothing;`);
  await db.query(`create table if not exists gaon_trial_01.owner_login (
    user_id uuid primary key references gaon_trial_01.staff_members, key_hash text unique not null);
    revoke all on gaon_trial_01.owner_login from public`);
  const { ownerHash, rotateOwner } = JSON.parse(readFileSync('public-key.json', 'utf8'));
  if (ownerHash) {
    if (!/^[a-f0-9]{64}$/.test(ownerHash)) throw Error('Invalid owner configuration');
    const changed = await db.query(
      `insert into gaon_trial_01.owner_login as o values ('a307d15d-0836-4ed7-a266-b903d96d01c5',$1)
       on conflict(user_id) do update set key_hash=excluded.key_hash where $2::boolean and o.key_hash<>excluded.key_hash`,
      [ownerHash,rotateOwner===true],
    );
    if (changed.rowCount && rotateOwner===true) {
      await db.query("delete from gaon_trial_01.mobile_sessions where user_id='a307d15d-0836-4ed7-a266-b903d96d01c5'");
    }
  }
  await db.query(readFileSync('descriptions.sql', 'utf8'));
  await db.query('select mobile_key from gaon_trial_01.reports limit 0');
  await db.query(readFileSync('electoral.sql','utf8'));
  await db.query(readFileSync('home.sql','utf8'));
  await db.query(readFileSync('work.sql','utf8'));
  await db.query(readFileSync('private-access.sql','utf8'));
  await db.query('commit');
} catch (e) {
  console.error('Pilot setup failed', e.code, e.position);
  process.exitCode = 1;
} finally {
  await db.end();
}
