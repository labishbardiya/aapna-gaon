import { randomBytes, createHash } from 'node:crypto';
import { z } from 'zod';
import sharp from 'sharp';
import { categories } from './report-categories.mjs';
import { check, limit, fingerprint } from './auth.mjs';
import { publicLimit } from './public-limits.mjs';
import { rank } from './match.mjs';

const text = (max) => z.string().trim().min(1).max(max);
const location = z.object({ ward: z.number().int().positive(), category: z.enum(categories) });
const report = location.extend({
  landmark: text(200),
  description: text(2000),
  key: z.uuidv4(),
  sharePhoto: z.boolean().optional(),
  caller: text(80).optional(),
  callback: z
    .string()
    .regex(/^[0-9]{10}$/)
    .optional(),
});
const code = z.string().regex(/^MS-[A-Z0-9]{18}$/);
export async function photo(value) {
  if (!value) return null;
  const input = Buffer.from(text(520000).parse(value), 'base64');
  try {
    const source = sharp(input, { limitInputPixels: 6000000 });
    const { format } = await source.metadata();
    check(['jpeg', 'png', 'webp'].includes(format));
    const jpeg = await source
      .rotate()
      .resize({ width: 1024, height: 1024, fit: 'inside', withoutEnlargement: true })
      .jpeg({ quality: 70 })
      .toBuffer();
    check(jpeg.length <= 350000);
    return jpeg;
  } catch {
    check(false, 'Choose a smaller photo');
  }
}
async function event(db, id, actor, action, note = null, status = null) {
  await db.query(
    `insert into mysociety.report_events(report_id,actor_id,event_type,note,new_status)
    values ($1,$2,$3,$4,$5)`,
    [id, actor, action, note, status],
  );
}
export async function file(db, b, key, actor, network) {
  const v = report.parse(b);
  await db.query('select pg_advisory_xact_lock(hashtextextended($1,1))', [v.key]);
  const hash = createHash('sha256')
    .update(JSON.stringify([v, b.photo || '', actor]))
    .digest('hex');
  const {
    rows: [prev],
  } = await db.query(
    'select ticket_code,public_number,owner_key,mobile_hash from mysociety.reports where mobile_key=$1',
    [v.key],
  );
  if (prev) {
    check(prev.owner_key === key && prev.mobile_hash === hash, 'Submission changed', 409);
    return { ticket: prev.ticket_code, ref: 'AG-' + prev.public_number };
  }
  await limit(db, 'file:' + key, actor ? 100 : 6, 86400);
  if (!actor) await publicLimit(db, limit, 'file', network, key);
  const image = await photo(b.photo);
  const ticket = 'MS-' + randomBytes(9).toString('hex').toUpperCase();
  const {
    rows: [row],
  } = await db.query(
    `insert into mysociety.reports
    (ticket_code,receipt_token_hash,ward_id,category,landmark,description,owner_key,mobile_key,mobile_hash,assisted,share_photo,private_name,private_phone)
    select $1,$2,id,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13 from mysociety.wards where id=$3 and active returning id,public_number`,
    [
      ticket,
      randomBytes(32).toString('hex'),
      v.ward,
      v.category,
      v.landmark,
      v.description,
      key,
      v.key,
      hash,
      !!actor,
      !!image && v.sharePhoto === true,
      v.caller,
      v.callback,
    ],
  );
  check(row, 'Unknown village');
  if (image) await db.query('insert into mysociety.report_photos values ($1,$2)', [row.id, image]);
  await event(db, row.id, actor, 'REPORT_CREATED', null, 'SUBMITTED');
  return { ticket, ref: 'AG-' + row.public_number };
}

const legacyTopic = ticket => 'gi_' + fingerprint('issue-v1:' + ticket);
export const recipientTopic = key => 'gi_' + fingerprint('recipient-v1:' + key);
export const issueTopic = (ticket, key) => process.env.ISSUE_TOPIC_WARMUP === '1'
  ? legacyTopic(ticket) : recipientTopic(key);

// Resolve membership from the installation key, independent of feed pagination.
export async function followed(db, key) {
  const { rows } = await db.query(
    `select r.ticket_code ticket,'AG-'||r.public_number ref,r.version,r.category,
      (select event_type from mysociety.report_events e where e.report_id=r.id order by e.id desc limit 1) event
    from mysociety.reports r where r.merged_into is null and (r.owner_key=$1 or (r.visibility='APPROVED' and exists
      (select 1 from mysociety.report_support s where s.report_id=r.id and s.reporter_key=$1)))
    order by r.updated_at desc`, [key],
  );
  return rows.map(row => ({ ...row, topic: issueTopic(row.ticket,key) }));
}

export async function dispatchFor(db, b) {
  const target = b.action === 'merge' ? b.target : b.ticket;
  // Merge transfers membership to the survivor before dispatch is computed.
  if (process.env.ISSUE_TOPIC_WARMUP !== '1') {
    const {rows:[row]} = await db.query(
      `select 'AG-'||r.public_number ref, r.owner_key,
        array(select distinct reporter_key from mysociety.report_support
          where report_id=r.id and reporter_key like 'app:%' order by reporter_key) supporters
        from mysociety.reports r where r.ticket_code=$1`, [target]);
    const recipients = new Set([row.owner_key,...row.supporters].filter(k=>k?.startsWith('app:')));
    return {ref:row.ref,action:b.action,topics:[...recipients].map(recipientTopic)};
  }
  const { rows } = await db.query(
    `select 'AG-'||r.public_number ref,r.ticket_code ticket,m.ticket_code source
     from mysociety.reports r left join mysociety.reports m on m.merged_into=r.id
     where r.ticket_code=$1`, [target],
  );
  const tickets = [target,...rows.map(x=>x.source).filter(Boolean)];
  return { ref:rows[0].ref, action:b.action, topics:tickets.map(legacyTopic) };
}

const affected = `(select count(*)::int from mysociety.report_support s where s.report_id=r.id and s.reporter_key like 'app:%')`;
// Share only in-flight ranking work within this server. Never share a response,
// resident identity or a completed result. Waiters hold no pool connections.
export function createMatcher(pool) {
  const pending = new Map();
  const collecting = new Map();
  async function candidates(ward, category, group, batch) {
    // A small collection window amortizes the same public scan across different
    // phrases. Freeze membership before reading the first row.
    await new Promise(resolve=>setTimeout(resolve,8));
    if (collecting.get(group) === batch) collecting.delete(group);
    const db = await pool.connect();
    try {
      await db.query('begin read only');
      await db.query(`declare open_matches no scroll cursor for
        select r.ticket_code ticket, mysociety.public_text(r.public_place) place,
          mysociety.public_text(coalesce(r.public_description,r.description)) description,
          ${affected}+1 affected
        from mysociety.reports r
        where r.visibility='APPROVED' and r.merged_into is null and r.status<>'RESOLVED'
          and r.ward_id=$1 and r.category=$2
        order by r.created_at desc,r.id desc`, [ward,category]);
      for (;;) {
        const {rows} = await db.query('fetch forward 256 from open_matches');
        const cache = new WeakMap();
        for (const [query,best] of batch.results)
          batch.results.set(query,rank(query,best.concat(rows),false,3,cache));
        if (rows.length < 256) break;
      }
      await db.query('commit');
      for (const [query,best] of batch.results)
        batch.results.set(query,best.map(row=>row.ticket));
    } catch (error) {
      await db.query('rollback');
      throw error;
    } finally {
      db.release();
    }
  }
  return async (body,key) => {
    const {ward,category} = location.parse(body);
    const query = text(2000).parse(body.text);
    const id = JSON.stringify([ward,category,query]);
    let batch = pending.get(id);
    if (!batch) {
      if (pending.size >= 1024) check(false,'Please retry shortly',503);
      const group = JSON.stringify([ward,category]);
      batch = collecting.get(group);
      if (!batch || batch.results.size >= 32) {
        // Bound temporary query state without reserving a connection for each waiter.
        batch = {results:new Map(),ids:[]};
        collecting.set(group,batch);
        batch.done = candidates(ward,category,group,batch).finally(()=>{
          for (const request of batch.ids) pending.delete(request);
        });
      }
      batch.results.set(query,[]);
      batch.ids.push(id);
      pending.set(id,batch);
    }
    await batch.done;
    const tickets = batch.results.get(query);
    // Read current public fields and flags again for each installation.
    return tickets.length ? feed(pool,body,key,null,tickets) : {items:[]};
  };
}

export async function feed(db, b, key, actor, tickets = null) {
  const match = b.action === 'match';
  const search = !actor && !match && b.search ? text(120).parse(b.search) : null;
  const filter = match ? location.parse(b) : null;
  const mode = actor ? 'admin' : match ? 'match' : b.mine ? 'mine' : 'feed';
  const offset = match
    ? 0
    : z
        .number()
        .int()
        .min(0)
        .max(1000000)
        .parse(b.offset ?? 0);
  const ward = !actor && !match && b.ward ? z.number().int().positive().parse(b.ward) : null;
  const stage =
    !actor && !match && b.stage
      ? z
          .enum(['SUBMITTED', 'IN_PROGRESS', 'RESOLVED', 'late', 'photos', 'referred', 'shared'])
          .parse(b.stage)
      : null;
  const query = match ? text(2000).parse(b.text) : search;
  // Full ranking scans visit every eligible complaint. Counting support per
  // candidate can trigger thousands of scans when one report has most votes.
  const groupSupport = query && !tickets;
  const votes = groupSupport ? 'coalesce(votes.total,0)' : affected;
  const supportJoin = groupSupport ? `left join (
    select report_id,count(*)::int total from mysociety.report_support
    where reporter_key like 'app:%' group by report_id
  ) votes on votes.report_id=r.id` : '';
  const sql = `select 'AG-'||r.public_number as ref, r.public_photo as before, mysociety.public_text(r.public_place) as place,
    case when $2='admin' then r.private_name end caller,case when $2='admin' then r.private_phone end callback,
    case when $2='admin' then r.share_photo end as consent,
    coalesce(r.status<>'RESOLVED' and r.due_on<(now() at time zone 'Asia/Kolkata')::date,false) late,
    mysociety.public_text(r.department) department,r.ticket_code ticket,r.ward_id ward,w.name village,r.category,r.status,r.visibility,r.version,r.due_on::text due,
    r.confirmed_at is not null confirmed, r.owner_key=$1 as mine, r.created_at created,
    exists(select 1 from mysociety.report_support s where s.report_id=r.id and s.reporter_key=$1) supported,
    ${votes}+1 affected,
    case when $2='admin' then r.description
      else mysociety.public_text(coalesce(r.public_description,r.description)) end description,
    case when $2='admin' then mysociety.public_text(coalesce(r.public_description,r.description)) end preview,
    case when $2='admin' then r.landmark end landmark,
    case when $2='admin' then exists(select 1 from mysociety.report_photos p where p.report_id=r.id) end photo,
    exists(select 1 from mysociety.resolution_evidence e where e.report_id=r.id and r.status='RESOLVED') evidence,
    parent.ticket_code merged,
    (select mysociety.public_text(note) from mysociety.report_events e where e.report_id=r.id
      and event_type in ('UPDATE','REFER','RESOLVE','REJECT','START','REOPEN') order by id desc limit 1) latest
    from mysociety.reports r join mysociety.wards w on r.ward_id=w.id
    left join mysociety.reports parent on parent.id=r.merged_into
    ${supportJoin}
    where ($8::int is null or r.ward_id=$8)
    ${tickets ? 'and r.ticket_code = any($12::text[])' : ''}
    and not (r.ticket_code = any($11::text[]))
    and ($9::text is null or (r.visibility<>'REJECTED' and r.merged_into is null and (
      r.status=$9 or ($9='late' and r.status<>'RESOLVED' and r.due_on<(now() at time zone 'Asia/Kolkata')::date)
      or ($9='referred' and r.department is not null and r.status<>'RESOLVED')
      or ($9='shared' and ${votes}>0)
      or ($9='photos' and r.public_photo and r.status='RESOLVED' and exists(select 1 from mysociety.resolution_evidence e where e.report_id=r.id)))))
    and ($10::text is null or 'AG-'||r.public_number=$10)
    and case $2
      when 'admin' then r.merged_into is null and r.visibility<>'REJECTED'
      when 'mine' then r.owner_key=$1 or (r.visibility='APPROVED' and exists
        (select 1 from mysociety.report_support s where s.report_id=r.id and reporter_key=$1))
      when 'match' then r.visibility='APPROVED' and r.merged_into is null and r.status<>'RESOLVED' and r.ward_id=$3 and r.category=$4
      else r.visibility='APPROVED' and r.merged_into is null end
    order by case when $2='admin' then case when r.visibility='PENDING_REVIEW' then 0 when r.status='RESOLVED' then 3
      when r.due_on<current_date then 1 else 2 end end,
      case when $5 then ${votes} end desc, r.created_at desc,r.id desc limit $6 offset $7`;
  const params = [
      key,
      mode,
      filter?.ward,
      filter?.category,
      !!actor || b.popular === true,
      query ? null : 30,
      search ? 0 : offset,
      ward,
      stage,
      b.ref
        ? z
            .string()
            .regex(/^AG-[0-9]{1,18}$/)
            .parse(b.ref)
        : null,
      b.exclude ? z.array(z.string().max(40)).max(10000).parse(b.exclude) : [],
    ];
  if (tickets) {
    const {rows} = await db.query(sql,[...params,tickets]);
    return {items:rank(query,rows)};
  }
  if (!query) return {items:(await db.query(sql,params)).rows};

  // The API transaction owns this cursor. One snapshot keeps ranking stable
  // across batches. Retain only the best prefix needed by the requested page.
  const keep = match ? 3 : offset + 30;
  let best = [];
  await db.query('declare report_candidates no scroll cursor for ' + sql, params);
  for (;;) {
    const {rows} = await db.query('fetch forward 256 from report_candidates');
    best = rank(query, best.concat(rows), !match, keep);
    if (rows.length < 256) break;
  }
  await db.query('close report_candidates');
  return {items:best.slice(offset)};
}
export async function change(db, b, key, actor, network) {
  const action = b.action;
  const ticket = code.parse(b.ticket);
  const target = action === 'merge' ? code.parse(b.target) : ticket;
  const { rows } = await db.query(
    `select * from mysociety.reports where ticket_code in ($1,$2) order by id for update`,
    [ticket, target],
  );
  const r = rows.find((x) => x.ticket_code === ticket);
  check(r && !r.merged_into, 'Issue changed. Refresh the feed.', 409);
  const visible = r.visibility === 'APPROVED',
    closed = r.status === 'RESOLVED';
  if (action === 'support') {
    check(visible && !closed && key !== r.owner_key, 'Support unavailable', 409);
    const added = await db.query(
      'insert into mysociety.report_support values ($1,$2) on conflict do nothing',
      [r.id, key],
    );
    if (added.rowCount) {
      await limit(db, 'support:' + key, 60, 86400);
      await publicLimit(db, limit, 'support', network, key);
    }
    return { supported: true };
  }
  check(r.version === b.version, 'Issue changed. Refresh the feed.', 409);
  if (action === 'confirm' || action === 'reopen') {
    check(
      visible && closed && !r.confirmed_at && r.owner_key === key,
      'Only the original device can confirm',
      403,
    );
    if (action === 'confirm')
      await db.query('update mysociety.reports set confirmed_at=now(), version=version+1 where id=$1', [
        r.id,
      ]);
    else {
      await db.query(
        "update mysociety.reports set status='IN_PROGRESS',version=version+1,resolved_at=null,updated_at=now() where id=$1",
        [r.id],
      );
      await db.query('delete from mysociety.resolution_evidence where report_id=$1', [r.id]);
    }
    await event(db, r.id, null, action.toUpperCase());
    return {};
  }
  check(actor, 'Admin required', 403);
  check(!closed && r.visibility !== 'REJECTED', 'Issue closed', 409);
  let note = null;
  if (action === 'merge') {
    const dest = rows.find((x) => x.ticket_code === target);
    check(
      dest &&
        dest.id !== r.id &&
        dest.visibility === 'APPROVED' &&
        dest.status !== 'RESOLVED' &&
        !dest.merged_into &&
        dest.category === r.category &&
        dest.ward_id === r.ward_id,
      'Select another open issue in this village and category',
    );
    await db.query(
      `insert into mysociety.report_support
      select $2,k from (select reporter_key k from mysociety.report_support where report_id=$1 union select $3::text) keys
      where k is not null and k is distinct from $4 on conflict do nothing`,
      [r.id, dest.id, r.owner_key, dest.owner_key],
    );
    await db.query('delete from mysociety.report_support where report_id=$1', [r.id]);
    await db.query(
      `update mysociety.reports set merged_into=$2,visibility='REJECTED',version=version+1,updated_at=now()
      where id=$1 or merged_into=$1`,
      [r.id, dest.id],
    );
    await db.query('update mysociety.reports set version=version+1,updated_at=now() where id=$1',[dest.id]);
    await event(db,dest.id,actor,'MERGE');
    note = dest.ticket_code;
  } else {
    const allowed = visible
      ? r.status === 'SUBMITTED'
        ? ['start', 'update', 'refer']
        : ['resolve', 'update', 'refer']
      : ['approve', 'reject'];
    check(allowed.includes(action), 'Invalid status change', 409);
    if (action === 'approve') {
      const place = b.place ? text(120).parse(b.place) : null;
      check(!b.showPhoto || r.share_photo, 'No photo consent');
      await db.query('update mysociety.reports set public_place=$2,public_photo=$3,public_description=mysociety.public_text($4) where id=$1', [
        r.id,
        place,
        b.showPhoto === true,
        text(2000).parse(b.publicDescription),
      ]);
    }
    if (action === 'refer')
      await db.query('update mysociety.reports set department=$2 where id=$1', [
        r.id,
        text(100).parse(b.note),
      ]);
    if (action !== 'approve') note = text(500).parse(b.note);
    const due = b.due ? z.iso.date().parse(b.due) : null;
    const image = action === 'resolve' ? await photo(b.photo) : null;
    check(
      action !== 'resolve' || (image && b.publish === true),
      'Attach and approve a resolution photo',
    );
    await db.query(
      `update mysociety.reports set version=version+1,updated_at=now(),
      visibility=case $2 when 'approve' then 'APPROVED' when 'reject' then 'REJECTED' else visibility end,
      status=case $2 when 'start' then 'IN_PROGRESS' when 'resolve' then 'RESOLVED' else status end,
      due_on=coalesce($3::date,due_on), resolved_at=case when $2='resolve' then now() else resolved_at end
      where id=$1`,
      [r.id, action, due],
    );
    if (image) await db.query('insert into mysociety.resolution_evidence values ($1,$2)', [r.id, image]);
  }
  await event(db, r.id, actor, action.toUpperCase(), note);
  return {};
}
