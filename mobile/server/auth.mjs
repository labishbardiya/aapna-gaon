import { createHash, createHmac } from 'node:crypto';
import { z } from 'zod';

export function check(ok, message = 'Invalid request', status = 400) {
  if (!ok) throw Object.assign(new Error(message), { httpStatus: status });
}
export const fingerprint = (value) =>
  createHmac('sha256', process.env.RECEIPT_SECRET)
    .update('mobile:' + value)
    .digest('hex');
const digest = (value) => createHash('sha256').update(value).digest('hex');

export async function limit(db, key, max, seconds) {
  const { rowCount } = await db.query(
    `insert into mysociety.mobile_limits as l values ($1,1, now()+make_interval(secs=>$2))
    on conflict (bucket) do update set attempts=case when l.expires_at<=now() then 1 else l.attempts+1 end,
    expires_at=case when l.expires_at<=now() then excluded.expires_at else l.expires_at end
    where l.expires_at<=now() or l.attempts<$3`,
    [fingerprint(key), seconds, max],
  );
  check(rowCount, 'Please try again later', 429);
}

async function provider(path, options) {
  const url = new URL('/auth/v1/' + path, process.env.SUPABASE_URL);
  check(url.protocol === 'https:' || url.hostname === '127.0.0.1', 'Auth configuration error', 503);
  const res = await fetch(url, {
    ...options,
    redirect: 'error',
    signal: AbortSignal.timeout(5000),
    headers: {
      apikey: process.env.SUPABASE_PUBLISHABLE_KEY,
      'Content-Type': 'application/json',
      ...options.headers,
    },
  });
  check(res.ok, 'Sign-in required', 401);
  return res.status === 204 ? {} : res.json();
}

export async function login(db, body) {
  const input = z.object({ email: z.email().max(254), password: z.string().min(1).max(256) }).parse(body);
  await limit(db, 'login:' + input.email.toLowerCase(), 10, 300);
  const session = await provider('token?grant_type=password', {
    method: 'POST',
    body: JSON.stringify(input),
  });
  const id = z.uuid().parse(session.user.id);
  const token = z.string().min(1).parse(session.access_token);
  const seconds = Math.min(28800, z.number().positive().parse(session.expires_in));
  const { rowCount } = await db.query(
    `with expired as (delete from mysociety.mobile_sessions where expires_at<=now())
    insert into mysociety.mobile_sessions(token_hash,user_id,expires_at)
    select $1,user_id,now()+make_interval(secs=>$3) from mysociety.staff_members where user_id=$2 and is_admin`,
    [digest(token), id, seconds],
  );
  check(rowCount, 'Administrator access required', 403);
  return { token };
}

export async function admin(db, auth, logout) {
  check(/^Bearer [^ ]+$/.test(auth || ''), 'Sign-in required', 401);
  const hash = digest(auth.slice(7));
  if (logout) {
    await db.query('delete from mysociety.mobile_sessions where token_hash=$1', [hash]);
    await provider('logout?scope=local', { method: 'POST', headers: { Authorization: auth } }).catch(
      () => null,
    );
    return {};
  }
  const {
    rows: [session],
  } = await db.query(
    `select user_id from mysociety.mobile_sessions join mysociety.staff_members using(user_id)
    where token_hash=$1 and expires_at>now() and is_admin`,
    [hash],
  );
  check(session, 'Sign-in required', 401);
  const user = await provider('user', { headers: { Authorization: auth } });
  check(user.id === session.user_id, 'Sign-in required', 401);
  return user.id;
}
