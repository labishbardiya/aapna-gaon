import {electoral, addSlip} from './electoral.mjs';
import {verifyDatabase} from '../hosted/backend/isolation.mjs';
import {imageBytes} from './images.mjs';
import { exchange, offerActivity } from './offers.mjs';
import { community, bloodExpiry } from './community.mjs';
import sharp from 'sharp';
import { createServer } from 'node:http';
import { Pool } from 'pg';
import { z } from 'zod';
import { categories } from './report-categories.mjs';
import { check, admin, fingerprint, login } from './auth.mjs';
import { createMatcher, file, feed, change, issueTopic, recipientTopic, followed, dispatchFor } from './issues.mjs';

const pool = new Pool({
  onConnect: verifyDatabase,
  connectionString: process.env.DATABASE_URL,
  max: 6,
  connectionTimeoutMillis: 3000,
  statement_timeout: 5000,
});
pool.on('error', () => console.error('Idle database connection lost'));
const text = (n) => z.string().trim().min(1).max(n);
const postKind = z.enum(['notice', 'scheme', 'facility', 'contact', 'event', 'lost', 'office', 'area', 'work']);
function postDate(kind, date) {
  if (date == null || !['event','work'].includes(kind)) return null;
  const day = z.iso.date().parse(date);
  if (kind === 'work') {
    const today = new Date(Date.now() + 330 * 60000).toISOString().slice(0,10);
    check(day <= today, 'Completion date cannot be in the future', 400);
  }
  return day;
}
const protectedActions = new Set([
  'addSlip',
  'changePassword',
  'shareOffer',
  'adminHistory',
  'queue',
  'refer',
  'boardAdmin',
  'moderateEntry',
  'inspectImage',
  'assist',
  'original',
  'approve',
  'start',
  'update',
  'reject',
  'resolve',
  'merge',
  'publish',
  'editNotice',
  'withdrawNotice',
]);
// One server instance has one verified deployment database. Only cache
// public reference data here. Never share feeds, activity or offer records.
let reference;
async function homeReference(db,token) {
  const now=Date.now();
  if (reference && reference.token===token && reference.expires>now) return reference.value;
  const previous=reference;
  const {rows:[row]}=await db.query(`select
    (select json_agg(w order by id) from
      (select id,name from mysociety.wards where active) w) wards,
    (select row_to_json(p) from (select title,detail from mysociety.village_posts
      where kind in ('notice','power','water') order by id desc limit 1) p) notice`);
  const value={init:{wards:row.wards??[],categories},notice:row.notice};
  // Do not resurrect an older read racing with a committed edit.
  if (reference===previous) reference={value,token,expires:now+15000};
  return value;
}

async function homeVersion(db,b,key){
  check(!b.mine && !b.search && !b.offset && !b.exclude && !b.ref && !b.stage && !b.ward);
  // Writes invalidate the token. Also cover local midnight and automatic
  // blood-request expiry, neither of which requires a write.
  const {rows:[row]}=await db.query(`select revision,
    (now() at time zone 'Asia/Kolkata')::date::text as day,
    (select count(*) from mysociety.community_board where kind='need'
      and state='active' and reviewed_by is null and ${bloodExpiry}>now()) as active
    from mysociety.home_revision`);
  return {token:row.revision,version:fingerprint(JSON.stringify([
    'home-v1',key,b.popular===true,row,categories,process.env.ISSUE_TOPIC_WARMUP
  ]))};
}

async function execute(db, b, key, user, network, durable, token) {
  switch (b.action) {
    case 'addSlip': return addSlip(db,b,user);
    case 'offerBlood':
    case 'shareOffer':
    case 'withdrawOffer':
    case 'matchContact':
    case 'acceptOffer':
      return exchange(db,b,key,user,network);
    case 'board':
    case 'boardAdmin':
    case 'submitEntry':
    case 'moderateEntry':
    case 'withdrawEntry':
    case 'boardImage':
    case 'inspectImage':
      return community(db, b, key, user, network, durable);
    case 'electoral': return electoral(db,b,key,network);
    case 'localities':
      return {
        items: (
          await db.query(`select w.id,w.name,count(r.id)::int total,count(r.id) filter(where r.status<>'RESOLVED')::int pending
        from mysociety.wards w left join mysociety.reports r on w.id=r.ward_id and r.visibility='APPROVED' and r.merged_into is null where w.active group by w.id order by w.id`)
        ).rows,
      };
    case 'init':
      return {
        wards: (await db.query('select id,name from mysociety.wards where active order by id')).rows,
        categories,
      };
    case 'receipt': {
      const attempt = z.uuidv4().parse(b.key);
      await db.query('select pg_advisory_xact_lock(hashtextextended($1,1))', [attempt]);
      const {rows} = await db.query(
        "select 'AG-'||public_number ref from mysociety.reports where mobile_key=$1 and owner_key=$2",
        [attempt,key],
      );
      return rows[0] ?? {};
    }
    case 'file':
    case 'assist':
      return file(db, b, key, user, network);
    case 'feed': {
      const result = await feed(db, b, key, user);
      if (b.home === true) {
        check(!b.mine && !b.search && !b.offset && !b.exclude && !b.ref && !b.stage && !b.ward);
        result.home = await homeReference(db,token);
      }
      if (b.home === true || (b.mine === true && b.activity === true)) {
        result.activity = await followed(db,key);
        result.offerUpdates = await offerActivity(db,key);
      }
      // Keep emergency notices independent of complaint pagination and ranking.
      if (!b.offset && !b.search && !b.ref && !b.stage && !b.ward) {
        result.bloodRequests = (
          await db.query(`select id,title,created_at created,${bloodExpiry} expires from mysociety.community_board
            where kind='need' and state='active' and reviewed_by is null and ${bloodExpiry}>now()
            order by created_at desc,id limit 30`)
        ).rows;
      }
      return result;
    }
    case 'queue':
    case 'match':
      return feed(db, b, key, user);
    case 'summary': {
      const {
        rows: [stats],
      } =
        await db.query(`select round(avg(extract(epoch from resolved_at-created_at)/86400) filter(where status='RESOLVED'),1) as days,count(*)::int total,count(*) filter(where status='IN_PROGRESS')::int active,
       count(*) filter(where status='RESOLVED')::int done,
       count(*) filter(where status<>'RESOLVED' and due_on<(now() at time zone 'Asia/Kolkata')::date)::int late
       from mysociety.reports where visibility='APPROVED' and merged_into is null`);
      return {
        ...stats,
        notice: (
          await db.query(
            "select title,detail from mysociety.village_posts where kind in ('notice','power','water') order by id desc limit 1",
          )
        ).rows[0],
      };
    }
    case 'before':
    case 'original':
    case 'evidence': {
      const {
        rows: [image],
      } = await db.query(
        user
          ? `select image,image_key from mysociety.reports r join mysociety.report_photos p on p.report_id=r.id where ticket_code=$1`
          : b.action === 'before'
            ? `select image,image_key from mysociety.reports r join mysociety.report_photos p on p.report_id=r.id where ticket_code=$1 and visibility='APPROVED' and public_photo and share_photo and merged_into is null`
            : `select image,image_key from mysociety.reports r join mysociety.resolution_evidence e on e.report_id=r.id
         where ticket_code=$1 and visibility='APPROVED' and status='RESOLVED'`,
        [text(32).parse(b.ticket)],
      );
      check(image, 'Image unavailable', 404);
      const source = await imageBytes(image);
      const bytes =
        b.action === 'before' && b.thumbnail === true
          ? await sharp(source)
              .resize({ width: 480, withoutEnlargement: true })
              .jpeg({ quality: 65 })
              .toBuffer()
          : source;
      return { image: bytes.toString('base64') };
    }
    case 'adminHistory':
    case 'history':
      return {
        items: (
          await db.query(
            `select event_type as event, e.created_at created,
      case when event_type in ('UPDATE','REFER','START','RESOLVE','REJECT') then mysociety.public_text(note) end note
      from mysociety.report_events e join mysociety.reports r on r.id=e.report_id
      where ticket_code=$1 and (r.visibility='APPROVED' or r.owner_key=$2 or $3::boolean)
      order by e.id desc limit case when $3 then null else 60 end`,
            [text(32).parse(b.ticket), key, Boolean(user)],
          )
        ).rows,
      };
    case 'facility': {
      const {
        rows: [place],
      } = await db.query(
        "select title,ward_id ward from mysociety.village_posts where kind='facility' and id=$1",
        [
          z
            .string()
            .regex(/^[0-9]{1,18}$/)
            .parse(b.id),
        ],
      );
      check(place, 'Unknown facility', 404);
      return place;
    }
    case 'village':
      // Derive completions from current public state so reopening never leaves a stale copy.
      if (b.kind === 'work') {
        const offset = z.number().int().nonnegative().parse(b.offset ?? 0);
        const result = await db.query(`select id,kind,title,detail,ref,category,village,
          (finished at time zone 'Asia/Kolkata')::date::text as date
        from (
          select p.id::text as id,'work' as kind,p.title,p.detail,
            null::text as ref,null::text as category,null::text as village,
            case when p.scheduled_for is null then p.created_at
              else (p.scheduled_for + (p.created_at at time zone 'Asia/Kolkata')::time)
                at time zone 'Asia/Kolkata' end as finished
          from mysociety.village_posts p where p.kind='work'
          union all
          select 'report:'||r.public_number,'resolution',
            mysociety.public_text(r.public_description),
            coalesce((select mysociety.public_text(e.note) from mysociety.report_events e
              where e.report_id=r.id and e.event_type='RESOLVE' order by e.id desc limit 1),''),
            'AG-'||r.public_number,r.category::text,w.name,r.resolved_at
          from mysociety.reports r join mysociety.wards w on w.id=r.ward_id
          where r.visibility='APPROVED' and r.status='RESOLVED' and r.merged_into is null
        ) completed order by finished desc nulls last,id desc limit 30 offset $1`, [offset]);
        return {items: result.rows};
      }
      return {
        items: (
          await db.query(
            `select id,kind,title,detail,scheduled_for::text as date,ward_id ward
      from mysociety.village_posts where (kind=$1 or ($1='notice' and kind in ('power','water'))) order by id desc limit 30 offset $2`,
            [
              postKind.parse(b.kind),
              z
                .number()
                .int()
                .nonnegative()
                .parse(b.offset ?? 0),
            ],
          )
        ).rows,
      };
    case 'editNotice':
    case 'withdrawNotice': {
      const id=z.string().regex(/^[1-9][0-9]{0,17}$/).parse(b.id);
      // Older clients send only the announcement id.
      const kind=z.enum(['notice','contact','area','scheme','office','event','work']).default('notice').parse(b.kind);
      const kinds=kind==='notice'?['notice','water','power']:[kind];
      const where='where id=$1 and kind::text=any($2::text[])';
      if (b.action==='editNotice' && kind==='contact')
        z.string().regex(/^[+]?[0-9]{3,15}$/).parse(b.detail);
      const result=b.action==='withdrawNotice'
        ? await db.query(`delete from mysociety.village_posts ${where}`,[id,kinds])
        : await db.query(`update mysociety.village_posts set title=$3,detail=$4,scheduled_for=$5 ${where}`,
          [id,kinds,text(120).parse(b.title),text(1500).parse(b.detail),
           postDate(kind, b.date)]);
      check(result.rowCount,'Entry unavailable',404);
      return {};
    }
    case 'publish': {
      const kind = postKind.parse(b.kind);
      if (kind === 'contact')
        z.string()
          .regex(/^[+]?[0-9]{3,15}$/)
          .parse(b.detail);
      await db.query(
        `insert into mysociety.village_posts(kind,title,detail,scheduled_for,ward_id,author_id)
        values ($1,$2,$3,$4,$5,$6)`,
        [
          kind,
          text(120).parse(b.title),
          text(1500).parse(b.detail),
          postDate(kind, b.date),
          kind === 'facility' ? z.number().int().positive().parse(b.ward) : null,
          user,
        ],
      );
      return {};
    }
    case 'apply':
    case 'requests':
    case 'certificates':
    case 'review':
    case 'monthly':
      check(false, 'Service retired', 404);
      break;
    default:
      return change(db, b, key, user, network);
  }
}
const citizenActions = new Set([
  'offerBlood','withdrawOffer','matchContact','acceptOffer',
  'init',
  'board',
  'boardImage',
  'submitEntry',
  'withdrawEntry',
  'localities','electoral',
  'before',
  'summary',
  'file',
  'receipt',
  'feed',
  'match',
  'evidence',
  'history',
  'facility',
  'village',
  'support',
  'confirm',
  'reopen',
]);
const updates = new Set(['approve','reject','start','refer','update','resolve','confirm','reopen','merge']);
async function handle(req, citizenOnly, sessions, dispatch, gateway, match, hooks) {
  check(req.method === 'POST' && req.url === '/v1', 'Unknown route', 404);
  check(req.headers['content-type']?.startsWith('application/json'), 'Expected JSON');
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    check(size < 550000, 'Upload too large', 413);
    chunks.push(chunk);
  }
  const b = z
    .object({ action: text(20) })
    .passthrough()
    .parse(JSON.parse(Buffer.concat(chunks).toString()));
  if (citizenOnly) check(citizenActions.has(b.action), 'Citizen access only', 403);
  const key =
    'app:' +
    fingerprint(
      z
        .string()
        .regex(/^[0-9a-f]{64}$/)
        .parse(req.headers['x-installation']),
    );
  if (b.action === 'login') return sessions.login(pool, b);
  if (b.action === 'logout') return sessions.admin(pool, req.headers.authorization, true);
  const user = protectedActions.has(b.action)
    ? await sessions.admin(pool, req.headers.authorization)
    : null;
  if (b.action === 'changePassword') {
    check(user && sessions.changePassword, 'Password management unavailable', 403);
    return sessions.changePassword(pool, user, b, req.headers.authorization);
  }
  let network;
  if (['file', 'support', 'submitEntry', 'offerBlood','electoral'].includes(b.action)) {
    if (gateway) {
      network = req.headers['x-gaon-network'];
      if (typeof network !== 'string' || !/^[0-9a-f]{64}$/.test(network)) {
        console.error('Missing gateway network scope');
        check(false, 'Please retry shortly', 503);
      }
    } else {
      network = fingerprint('peer:' + req.socket.remoteAddress);
    }
  }
  // Keep the original transaction for custom ordering and exclusions.
  if (b.action === 'match' && !b.ref && !b.exclude && b.popular !== true)
    return match(b,key);
  const db = await pool.connect();
  try {
    const home=b.action==='feed' && b.home===true;
    await db.query(home?'begin isolation level repeatable read read only':'begin');
    const current=home?await homeVersion(db,b,key):null;
    if (current && b.conditional===true && current.version===b.revision){
      await db.query('commit');
      return {unchanged:true,revision:current.version};
    }
    const data = await execute(db, b, key, user, network,
      !gateway || req.headers['x-gaon-outbox'] === 'v1',current?.token);
    if (!dispatch || req.headers['x-issue-dispatch'] !== 'v1') delete data._issueDispatch;
    if ((b.action === 'submitEntry' && b.kind === 'need') || (b.action==='board' && b.section==='blood'))
      data.issueTopic = recipientTopic(key);
    if (b.action === 'file' || b.action === 'assist' || b.action === 'support')
      data.issueTopic = issueTopic(b.action === 'support' ? b.ticket : data.ticket, key);
    if (b.action === 'feed' && data.activity?.length && process.env.ISSUE_TOPIC_WARMUP === '1')
      data.issueTopic = recipientTopic(key);
    if (dispatch && req.headers['x-issue-dispatch'] === 'v1' && updates.has(b.action))
      data._issueDispatch = await dispatchFor(db, b);
    // Only record server-authorized operations. Never persist a request body or bearer credential.
    if (user || b.action === 'matchContact') {
      if (b.ticket && typeof b.ticket === 'string' && ['approve','reject','start','update','refer',
        'resolve','adminHistory','original','merge'].includes(b.action)) {
        await db.query(`insert into mysociety.admin_audit(actor,action,target)
          values ($1,$2,(select id from mysociety.reports where ticket_code=$3))`,[user,b.action,b.ticket]);
      } else {
        const id = ['matchContact','shareOffer'].includes(b.action) ? b.offer :
          ['moderateEntry','inspectImage'].includes(b.action) ? b.id : null;
        await db.query('insert into mysociety.admin_audit(actor,action,target) values ($1,$2,$3)',
          [user,b.action,id]);
      }
    }
    await db.query('commit');
    if (b.photo && ['file','assist','resolve','submitEntry'].includes(b.action))
      hooks.afterPhotoCommit?.(pool);
    if (['publish','editNotice','withdrawNotice'].includes(b.action))
      reference={expires:0};
    if (b.conditional===true && (
        (b.action==='feed' && b.home===true) ||
        b.action==='localities' ||
        (b.action==='village' && ['notice','area'].includes(b.kind)))) {
      // Hash the authorized snapshot, including installation-specific state.
      // No client token can suppress the authorization or visibility checks.
      const revision=current?.version ?? fingerprint(JSON.stringify([key,b.action,data]));
      if (revision===b.revision) return {unchanged:true,revision};
      data.revision=revision;
    }
    return data;
  } catch (e) {
    await db.query('rollback');
    throw e;
  } finally {
    db.release();
  }
}
export function server({ citizenOnly = false, gateway = false, dispatch = false, sessions = { login, admin }, ...hooks } = {}) {
  const match = createMatcher(pool);
  return createServer(async (req, res) => {
    const started = performance.now();
    res.setHeader('Content-Type', 'application/json');
    res.setHeader('Cache-Control', 'private, no-store');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    try {
      res.end(JSON.stringify(await handle(req, citizenOnly, sessions, dispatch, gateway, match, hooks)));
    } catch (e) {
      const invalid =
        e instanceof z.ZodError ||
        e instanceof SyntaxError ||
        ['23503', '23514', '22008'].includes(e.code);
      res.statusCode = e.httpStatus || (invalid ? 400 : 503);
      if (res.statusCode === 503) console.error('Mobile API failure', e.code || e.name);
      res.end(
        JSON.stringify({
          error: e.httpStatus
            ? e.message
            : invalid
              ? 'Check the fields and try again'
              : 'Service unavailable',
        }),
      );
    } finally {
      if (process.env.GAON_METRICS === '1') console.info(JSON.stringify({
        metric:'api',status:res.statusCode,ms:Math.round(performance.now()-started),
        waiting:pool.waitingCount,
      }));
    }
  });
}
if (import.meta.main) {
  if (!process.env.DATABASE_URL || (process.env.RECEIPT_SECRET || '').length < 32)
    throw Error('Missing database or secret');
  server().listen(Number(process.env.PORT || 3280), process.env.HOST || '127.0.0.1');
}
export const close = () => pool.end();
