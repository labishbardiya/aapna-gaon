// The owner password is a machine-generated 130-bit key. Guest codes expire after one use.
import { createHash, randomBytes } from 'node:crypto';
import { check, limit } from './mobile/server/auth.mjs';
const digest = (value) => createHash('sha256').update(value).digest('hex');
export async function login(db, body) {
  const invalid = 'Invalid admin password or code';
  check(body.email === 'admin@pilot.local' && typeof body.password === 'string', invalid, 401);
  const password = body.password.trim();
  const once = /^\d{10}$/.test(password);
  const owner = password.toUpperCase().replaceAll('-', '');
  check(once || /^[A-HJ-NP-Z2-9]{26}$/.test(owner), invalid, 401);
  await limit(db, once ? 'pilot-login' : 'pilot-owner', 10, 300);
  const token = randomBytes(32).toString('hex');
  const credential = once
    ? 'delete from gaon_trial_01.access_codes where code_hash=$1 and expires_at>now() returning user_id'
    : 'select user_id from gaon_trial_01.owner_login where key_hash=$1';
  const result = await db.query(
    `with used as (${credential})
    insert into gaon_trial_01.mobile_sessions(token_hash,user_id,expires_at)
    select $2,user_id,now()+interval '1 hour' from used join gaon_trial_01.staff_members using(user_id) where is_admin`,
    [digest(once ? password : 'owner-v1:' + owner), digest(token)],
  );
  check(result.rowCount, invalid, 401);
  return { token };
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
