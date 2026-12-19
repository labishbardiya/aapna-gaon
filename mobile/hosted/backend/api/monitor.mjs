import {verifyDatabase} from '../isolation.mjs';
import { randomInt, createHash, verify, createPublicKey } from 'node:crypto';
import pg from 'pg';
import jwk from '../public-key.json' with { type: 'json' };
const key = createPublicKey({ key: jwk, format: 'jwk' });
const pool = new pg.Pool({
  onConnect: verifyDatabase,
  connectionString: process.env.DATABASE_URL,
  max: 1,
  connectionTimeoutMillis: 5000,
});
export default async function handler(req, res) {
  res.setHeader('Cache-Control', 'private,no-store');
  const issue = req.headers['x-operation'] === 'issue';
  const time = req.headers['x-time'] || '';
  if (
    req.method !== 'POST' ||
    !/^\d{13}$/.test(time) ||
    Math.abs(Date.now() - Number(time)) > 30000 ||
    !verify(
      null,
      Buffer.from((issue ? 'issue-trial:' : 'read-trial:') + time),
      key,
      Buffer.from(req.headers['x-proof'] || '', 'base64'),
    )
  )
    return res.status(403).end();
  if (issue) {
    const code = String(randomInt(1000000000, 10000000000));
    await pool.query(
      `insert into gaon_trial_01.access_codes values($1,'a307d15d-0836-4ed7-a266-b903d96d01c5',now()+interval '5 minutes')
    on conflict(user_id) do update set code_hash=excluded.code_hash, expires_at=excluded.expires_at`,
      [createHash('sha256').update(code).digest('hex')],
    );
    return res.json({ code });
  }
  const { rows } = await pool.query(
    'select ticket_code ticket,created_at created,w.name village,r.category,r.description,r.landmark,r.status,r.visibility,p.image from gaon_trial_01.reports r join gaon_trial_01.wards w on w.id=r.ward_id left join gaon_trial_01.report_photos p on p.report_id=r.id order by r.created_at desc limit 8',
  );
  return res.json(rows.map(({ image, ...fields }) => ({ ...fields, image: image?.toString('base64') })));
}
