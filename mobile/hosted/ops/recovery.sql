-- Install manually on a dedicated database after enabling cron, net and vault.
-- Never put a bearer token in cron.job or in the migration.
begin;
create table if not exists gaon_trial_01.recovery_runs (
  id bigint primary key, started_at timestamptz not null default now()
);
revoke all on gaon_trial_01.recovery_runs from public;
create or replace function gaon_trial_01.recover_alerts() returns void
language plpgsql security invoker set search_path = pg_catalog as $$
declare
  target text;
  token text;
  invocation bigint;
begin
  select decrypted_secret into strict target from vault.decrypted_secrets where name='gaon_gateway';
  select decrypted_secret into strict token from vault.decrypted_secrets where name='gaon_worker';
  if target is null or target not in ('https://aapno-gaon-mobile-pilot.vercel.app',
      'https://aapna-gaon-gateway-staging.vercel.app') or coalesce(length(token),0)<32 then
    raise exception 'Invalid recovery configuration';
  end if;
  delete from gaon_trial_01.recovery_runs where started_at < now()-interval '1 day';
  -- Avoid polling the HTTP gateway on idle minutes. A heartbeat tests it every five minutes.
  if not exists (select from gaon_trial_01.alert_outbox where state in ('pending','sending') and available_at<=now())
    and exists (select from gaon_trial_01.recovery_runs where started_at>now()-interval '5 minutes') then
    return;
  end if;
  select net.http_get(url:=target||'/api/drain',
    headers:=jsonb_build_object('Authorization','Bearer '||token), timeout_milliseconds:=65000) into invocation;
  insert into gaon_trial_01.recovery_runs(id) values(invocation);
end $$;
revoke all on function gaon_trial_01.recover_alerts() from public;

create or replace view gaon_trial_01.recovery_health as
select
  (select max(r.started_at) from gaon_trial_01.recovery_runs r join net._http_response h on h.id=r.id
   where h.status_code=204 and not h.timed_out) last_success,
  count(*) filter(where state='failed' and updated_at>now()-interval '1 day') failures_24h,
  count(*) filter(where state in ('pending','sending')) outstanding,
  coalesce(max(extract(epoch from now()-available_at)) filter(
    where state in ('pending','sending') and available_at<now()),0)::int overdue_seconds
from gaon_trial_01.alert_outbox;
revoke all on gaon_trial_01.recovery_health from public;
select cron.schedule('gaon-recover','* * * * *','select gaon_trial_01.recover_alerts()');
commit;

-- An idle queue is healthy only if the gateway still responds to heartbeats.
create or replace view gaon_trial_01.recovery_monitor as
select last_success, failures_24h, outstanding, overdue_seconds,
  (last_success is null or last_success <= now() - interval '10 minutes') as heartbeat_missing,
  (failures_24h > 0 or overdue_seconds > 180) as delivery_alert
from gaon_trial_01.recovery_health;
revoke all on gaon_trial_01.recovery_monitor from public;
