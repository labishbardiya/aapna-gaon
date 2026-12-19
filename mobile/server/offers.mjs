import { z } from 'zod';
import { check, limit } from './auth.mjs';
import { publicLimit } from './public-limits.mjs';
import { recipientTopic } from './issues.mjs';

const active = `r.kind='need' and r.state='active' and r.reviewed_by is null
  and r.created_at + interval '24 hours' > clock_timestamp()`;

export async function exchange(db, b, key, admin, network) {
  const id = z.uuid().parse(b.id);
  const { rows: [request] } = await db.query(
    `select owner_key,phone from mysociety.community_board r where id=$1 and ${active} for update`, [id]);
  check(request, 'Request unavailable', 404);
  const owner = request.owner_key === key;
  if (b.action === 'offerBlood') {
    const phone = z.string().regex(/^[0-9]{10}$/).parse(b.phone);
    check(b.consent === true && !owner && phone !== request.phone, 'Check volunteer details');
    await limit(db, 'offer:' + key, 10, 86400);
    await publicLimit(db, limit, 'board', network, key);
    const added = await db.query(
      'insert into mysociety.blood_offers(request_id,volunteer_key,phone) values($1,$2,$3) on conflict do nothing',
      [id,key,phone]);
    check(added.rowCount, 'Already offered', 409);
    return { issueTopic:recipientTopic(key), _issueDispatch:{
      action:b.action, ref:'blood', topics:[recipientTopic(request.owner_key)] } };
  }
  const {rows:[pair]} = await db.query(
    'select * from mysociety.blood_offers where request_id=$1 and id=$2 for update',
    [id,z.uuid().parse(b.offer)]);
  check(pair && (admin || owner || pair.volunteer_key === key), 'Offer unavailable', 404);
  if (b.action === 'withdrawOffer') {
    await db.query('delete from mysociety.blood_offers where id=$1',[pair.id]);
    return {};
  }
  if (b.action === 'acceptOffer') {
    check(owner && b.consent === true, 'Requester consent required',403);
    await db.query('update mysociety.blood_offers set accepted_at=coalesce(accepted_at,now()) where id=$1',[pair.id]);
    return {issueTopic:recipientTopic(key)};
  }
  if (b.action === 'shareOffer') {
    check(admin && pair.accepted_at && !pair.shared_at,'Cannot share this offer',409);
    await db.query('update mysociety.blood_offers set shared_by=$2,shared_at=now() where id=$1',[pair.id,admin]);
    return {_issueDispatch:{action:b.action,ref:'blood',topics:[request.owner_key,pair.volunteer_key].map(recipientTopic)}};
  }
  check(b.action === 'matchContact' && pair.shared_at, 'Contact unavailable',403);
  return { phone:owner ? pair.phone : request.phone };
}

export async function attachOffers(db, rows, key, admin) {
  const requests = rows.filter(r=>r.kind==='need');
  if (!requests.length) return;
  const {rows:offers} = await db.query(
    `select o.request_id,o.id,o.accepted_at is not null accepted,o.shared_at is not null shared,
      case when $3 then o.phone end phone
     from mysociety.blood_offers o join mysociety.community_board r on r.id=o.request_id
     where r.id=any($1::uuid[]) and ${active} and ($3 or r.owner_key=$2 or o.volunteer_key=$2)
     order by o.offered_at,o.id`,[requests.map(r=>r.id),key,!!admin]);
  for (const row of requests) row.offers=offers.filter(o=>o.request_id===row.id);
}

export async function offerActivity(db,key) {
  return (await db.query(
    `select o.id ticket,'blood' ref,case when shared_at is null then 'OFFER' else 'SHARED' end event,
       case when shared_at is null then 1 else 2 end version
     from mysociety.blood_offers o join mysociety.community_board r on r.id=o.request_id
     where ${active} and (r.owner_key=$1 or (o.volunteer_key=$1 and shared_at is not null))
     order by o.offered_at desc limit 100`,[key])).rows;
}
