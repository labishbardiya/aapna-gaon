// A fresh lease fences off late acknowledgements from a previous worker.
export async function outbox(db, {op, id = null, lease}) {
  if (op === 'health') {
    const {rows:[health]} = await db.query(`select
      count(*) filter(where state='failed' and updated_at>now()-interval '1 day')::int failures,
      count(*) filter(where state in ('pending','sending'))::int outstanding,
      coalesce(max(extract(epoch from now()-available_at)) filter(
        where state in ('pending','sending') and available_at<now()),0)::int overdue
      from mysociety.alert_outbox
      where state in ('pending','sending') or
        (state='failed' and updated_at>now()-interval '1 day')`);
    return health;
  }
  if (op === 'claim') {
    await db.query(`update mysociety.alert_outbox o
      set state=case when attempts>=5 then 'failed' else 'expired' end,
          lease=null,updated_at=now()
      from mysociety.community_board b where b.id=o.request_id
        and o.state in ('pending','sending') and o.available_at<=now()
        and (o.attempts>=5 or b.created_at<=now()-interval '24 hours' or b.state<>'active')`);
    const {rows} = await db.query(`with candidate as (
      select o.request_id from mysociety.alert_outbox o
      join mysociety.community_board b on b.id=o.request_id
      where o.state in ('pending','sending') and o.available_at<=now() and o.attempts<5
        and ($1::uuid is null or o.request_id=$1)
        and b.kind='need' and b.state='active' and b.reviewed_by is null
        and b.created_at>now()-interval '24 hours'
      order by o.available_at,o.request_id limit 1 for update of o skip locked
    ) update mysociety.alert_outbox o set state='sending', lease=gen_random_uuid(),
      attempts=attempts+1,available_at=now()+interval '90 seconds',updated_at=now()
      from candidate c where o.request_id=c.request_id returning o.request_id id,o.lease`,[id]);
    return rows[0] ?? null;
  }
  if (op === 'check') {
    const {rows} = await db.query(`select b.title,
      floor(extract(epoch from b.created_at+interval '24 hours'))::bigint expires
      from mysociety.alert_outbox o join mysociety.community_board b on b.id=o.request_id
      where o.request_id=$1 and o.lease=$2 and o.state='sending' and o.available_at>now()
      and b.kind='need' and b.state='active' and b.reviewed_by is null
      and b.created_at>now()-interval '24 hours'`,[id,lease]);
    return rows[0] ?? null;
  }
  if (!['sent','retry','failed','expired'].includes(op)) throw Error('Bad operation');
  const {rows} = await db.query(`update mysociety.alert_outbox set
    state=case when $3='retry' then case when attempts>=5 then 'failed' else 'pending' end else $3 end,
    available_at=now()+make_interval(secs=>30*(1 << (attempts-1))),lease=null,updated_at=now()
    where request_id=$1 and lease=$2 and state='sending' and available_at>now() returning state`, [id,lease,op]);
  return rows[0] ?? null;
}
