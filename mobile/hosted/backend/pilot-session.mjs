// The owner password is a machine-generated 130-bit key. Guest codes expire after one use.
import { createHash, randomBytes, scrypt } from 'node:crypto';
import { promisify } from 'node:util';
import { check, limit, fingerprint } from './mobile/server/auth.mjs';
const digest = (value) => createHash('sha256').update(value).digest('hex');
const derive = promisify(scrypt);
const validPassword = value => typeof value === 'string' && value === value.trim() &&
  [...value].length >= 15 && [...value].length <= 128;

// Sign-in is password-only. Use a deployment-specific keyed derivation for
// indexed lookup, with a distinct domain from receipt and session keys.
async function credential(password) {
  const key = await derive(password, fingerprint('admin-password-v2'), 32,
    {N:131072,r:8,p:1,maxmem:192*1024*1024});
  return 's2:' + key.toString('hex');
}
async function candidates(password) {
  const keys = [];
  const owner = password.toUpperCase().replaceAll('-', '');
  if (/^[A-HJ-NP-Z2-9]{26}$/.test(owner)) keys.push(digest('owner-v1:' + owner));
  if (validPassword(password)) keys.push(await credential(password));
  return keys;
}

export async function login(db, body) {
  const invalid = 'Invalid admin password or code';
  check(body.email === 'admin@pilot.local' && typeof body.password === 'string' && body.password.length<=256, invalid, 401);
  const password = body.password.trim();
  const once = /^\d{10}$/.test(password);
  await limit(db, once ? 'pilot-login' : 'pilot-owner', 10, 300);
  const token = randomBytes(32).toString('hex');
  const lookup = once
    ? 'delete from gaon_trial_01.access_codes where code_hash=$1 and expires_at>now() returning user_id'
    : 'select user_id from gaon_trial_01.owner_login where key_hash=any($1::text[]) for share';
  const result = await db.query(
    `with used as (${lookup})
    insert into gaon_trial_01.mobile_sessions(token_hash,user_id,expires_at)
    select $2,user_id,now()+interval '1 hour' from used join gaon_trial_01.staff_members using(user_id) where is_admin`,
    [once ? digest(password) : await candidates(password), digest(token)],
  );
  check(result.rowCount===1, invalid, 401);
  return { token };
}

export async function changePassword(pool, user, body, auth) {
  const {currentPassword, newPassword} = body;
  check(typeof currentPassword==='string' && currentPassword.length<=256 && validPassword(newPassword),
    'Use 15 to 128 characters without leading or trailing spaces');
  await limit(pool,'change-password:'+user,5,300);
  const old = await candidates(currentPassword.trim());
  const next = await candidates(newPassword);
  check(!old.some(k=>next.includes(k)), 'Choose a different password');
  const db=await pool.connect();
  try {
    await db.query('begin');
    const changed=await db.query(
      `update gaon_trial_01.owner_login set key_hash=$3
       where user_id=$1 and key_hash=any($2::text[])
       and not exists(select 1 from gaon_trial_01.owner_login where key_hash=any($4::text[]))`,
      [user,old,next.at(-1),next]);
    check(changed.rowCount,'Check current password or choose another password',403);
    check(await admin(db,auth)===user,'Sign-in required',401);
    await db.query('delete from gaon_trial_01.access_codes where user_id=$1',[user]);
    await db.query('delete from gaon_trial_01.mobile_sessions where user_id=$1',[user]);
    await db.query('commit');
    return {changed:true};
  } catch(e) {
    await db.query('rollback');
    check(e.code!=='23505','Check current password or choose another password',403);
    throw e;
  } finally { db.release(); }
}

export async function admin(db, auth, logout) {
  check(/^Bearer [0-9a-f]{64}$/.test(auth || ''), 'Sign-in required', 401);
  const args = [digest(auth.slice(7))];
  if (logout) {
    await db.query('delete from gaon_trial_01.mobile_sessions where token_hash=$1', args);
    return {};
  }
  const { rows } = await db.query(
    'select user_id from gaon_trial_01.mobile_sessions join gaon_trial_01.staff_members using(user_id) where token_hash=$1 and expires_at>now() and is_admin',
    args,
  );
  check(rows.length, 'Sign-in required', 401);
  return rows[0].user_id;
}
