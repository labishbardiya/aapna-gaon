-- Run only in an empty disposable database. No extensions or external calls.
\set ON_ERROR_STOP on
create schema gaon_trial_01;
create schema vault;
create schema net;
create schema cron;
create table gaon_trial_01.alert_outbox(state text,updated_at timestamptz,available_at timestamptz);
create table vault.decrypted_secrets(name text,decrypted_secret text);
insert into vault.decrypted_secrets values ('gaon_gateway','https://aapna-gaon-gateway-staging.vercel.app'),('gaon_worker',repeat('x',32));
create table net._http_response(id bigserial primary key,status_code int,timed_out boolean);
create function net.http_get(url text,headers jsonb,timeout_milliseconds int) returns bigint language plpgsql as $$
declare n bigint;
begin
  if url<>'https://aapna-gaon-gateway-staging.vercel.app/api/drain' or
    headers->>'Authorization'<>'Bearer '||repeat('x',32) then raise exception 'Incorrect request'; end if;
  insert into net._http_response(status_code,timed_out) values(204,false) returning id into n;
  return n;
end $$;
create function cron.schedule(text,text,text) returns int language sql as 'select 1';
\ir recovery.sql
select gaon_trial_01.recover_alerts();
select gaon_trial_01.recover_alerts();
do $$ begin
  if (select count(*) from net._http_response)<>1 then raise exception 'Idle polling'; end if;
  insert into gaon_trial_01.alert_outbox values ('pending',now(),now()-interval '4 minutes'),('failed',now(),now());
  perform gaon_trial_01.recover_alerts();
  if (select count(*) from net._http_response)<>2 or not exists
    (select from gaon_trial_01.recovery_health where last_success is not null and overdue_seconds>=240
    and failures_24h=1 and outstanding=1) then raise exception 'Health mismatch'; end if;
end $$;

do $$ begin
  if not exists (select from gaon_trial_01.recovery_monitor where delivery_alert and not heartbeat_missing)
    then raise exception 'Expected delivery alarm'; end if;
  truncate gaon_trial_01.alert_outbox;
  update gaon_trial_01.recovery_runs set started_at=now()-interval '11 minutes';
  if not exists (select from gaon_trial_01.recovery_monitor where heartbeat_missing and not delivery_alert)
    then raise exception 'Missing idle heartbeat went unnoticed'; end if;
  perform gaon_trial_01.recover_alerts();
  update net._http_response set timed_out=true;
  if not (select heartbeat_missing from gaon_trial_01.recovery_monitor)
    then raise exception 'Timeout counted as success'; end if;
  update gaon_trial_01.recovery_runs set started_at=now()-interval '6 minutes';
  perform gaon_trial_01.recover_alerts();
  if (select heartbeat_missing or delivery_alert from gaon_trial_01.recovery_monitor)
    then raise exception 'Recovery did not clear alarms'; end if;
end $$;
