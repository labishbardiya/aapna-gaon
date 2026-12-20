import {imageBytes} from './images.mjs';
import { attachOffers } from './offers.mjs';
import { z } from 'zod';
import { check, limit, fingerprint } from './auth.mjs';
import { publicLimit } from './public-limits.mjs';
import { photo } from './issues.mjs';
export const bloodExpiry = "created_at + interval '24 hours'";
const group = z.enum(['A+', 'A-', 'B+', 'B-', 'O+', 'O-', 'AB+', 'AB-']);
const field = (n) => z.string().trim().min(1).max(n);
const types = z.enum(['lost', 'found', 'need', 'donor']);
export async function community(db, b, key, admin, network, durable = true) {
  const table = 'mysociety.community_board';
  if (b.action === 'submitEntry') {
    const kind = types.parse(b.kind);
    const publicItem = ['lost', 'found'].includes(kind);
    check(b.consent === true, 'Consent required');
    if (kind === 'need') check(b.publishGroup === true, 'Update the app to publish a blood request');
    const title = publicItem ? field(100).parse(b.title) : group.parse(b.title);
    const place = field(120).parse(b.place);
    const detail = z
      .string()
      .trim()
      .max(500)
      .parse(b.detail ?? '');
    const person = field(80).parse(b.person);
    const phone = z
      .string()
      .regex(/^[0-9]{10}$/)
      .parse(b.phone);
    // Older preview builds have no submission key. New clients reuse it on retry.
    const token = kind === 'need' && b.submissionKey !== undefined
      ? fingerprint(key + ':' + z.uuidv4().parse(b.submissionKey)) : null;
    const hash = token && fingerprint(JSON.stringify([title, place, detail, person, phone]));
    if (token) {
      await db.query('select pg_advisory_xact_lock(hashtextextended($1,2))', [token]);
      const { rows: [prior] } = await db.query(
        'select request_id, payload_hash from mysociety.blood_receipts where token=$1', [token]);
      if (prior) {
        check(prior.payload_hash === hash, 'Submission changed', 409);
        return { id:prior.request_id, replayed:true };
      }
    }
    await limit(db, 'community:' + key, 10, 86400);
    await publicLimit(db, limit, kind === 'need' ? 'need' : 'board', network, key);
    const image = publicItem ? await photo(b.photo) : null;
    const { rows } = await db.query(
      `insert into ${table}(owner_key,kind,title,place,detail,person,phone,image,state)
    values ($1,$2,$3,$4,$5,$6,$7,$8,case when $2='need' then 'active' else 'pending' end) on conflict do nothing returning id`,
      [key, kind, title, place, detail, person, phone, image],
    );
    check(rows.length, 'Existing registration', 409);
    if (token) await db.query(
      'insert into mysociety.blood_receipts(token,payload_hash,request_id) values ($1,$2,$3)',
      [token, hash, rows[0].id]);
    if (durable && kind === 'need') await db.query(
      'insert into mysociety.alert_outbox(request_id) values ($1)', [rows[0].id]);
    return rows[0];
  }
  if (b.action === 'boardImage' || b.action === 'inspectImage') {
    const { rows } = await db.query(
      `select image,image_key from ${table} where id=$1 and (image is not null or image_key is not null) and (state='active' or $2)`,
      [z.uuid().parse(b.id), !!admin],
    );
    check(rows.length, 'Unavailable', 404);
    return { image: (await imageBytes(rows[0])).toString('base64') };
  }
  if (b.action === 'moderateEntry' || b.action === 'withdrawEntry') {
    const id = z.uuid().parse(b.id);
    if (admin && b.state === 'active') {
      const result = await db.query(
        `update ${table} set state='active',reviewed_by=$2 where id=$1 and state='pending'`,
        [id, admin],
      );
      check(result.rowCount, 'Entry unavailable', 409);
    } else {
      check(b.state === 'closed');
      const result = await db.query(`delete from ${table} where id=$1 and (owner_key=$2 or $3)`, [
        id,
        key,
        !!admin,
      ]);
      check(result.rowCount, 'Entry unavailable', 404);
    }
    return {};
  }
  const kinds = b.section === 'blood' ? ['donor', 'need'] : ['lost', 'found'];
  const offset = z
    .number()
    .int()
    .min(0)
    .max(100000)
    .parse(b.offset ?? 0);
  const { rows } = await db.query(
    `select id,kind,state,created_at created,case when kind='need' then ${bloodExpiry} end expires,owner_key=$1 mine,
  mysociety.public_text(title) title,
  case when kind='need' and not $2 and owner_key<>$1 then '' else mysociety.public_text(place) end place,
  case when kind='need' and not $2 and owner_key<>$1 then '' else mysociety.public_text(detail) end detail,
  (image is not null or image_key is not null) photo,case when $2 then person end person,case when $2 then phone end phone
  from ${table} where kind=any($3) and (kind<>'need' or ${bloodExpiry}>now()) and ($2 or owner_key=$1 or (kind in ('lost','found') and state='active')
    or (kind='need' and state='active' and reviewed_by is null))
  order by (state='pending') desc,created_at desc limit 30 offset $4`,
    [key, !!admin, kinds, offset],
  );
  const counts =
    b.section === 'blood'
      ? (
          await db.query(
            `select title as name,count(*)::int total from ${table} where kind='donor' and state='active' group by title`,
          )
        ).rows
      : [];
  if (b.section === 'blood') await attachOffers(db,rows,key,admin);
  return { items: rows, counts };
}
