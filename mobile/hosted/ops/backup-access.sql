-- Run as schema owner. The optional export role is provisioned separately.
do $backup$
declare
  target record;
begin
  if to_regrole('gaon_backup_reader') is null then return; end if;
  if exists(select from pg_roles where rolname='gaon_backup_reader' and
     (rolsuper or rolbypassrls or rolcreaterole or rolcreatedb)) then
    raise exception 'Expected a restricted archive reader';
  end if;
  grant usage on schema gaon_trial_01 to gaon_backup_reader;
  grant select on all sequences in schema gaon_trial_01 to gaon_backup_reader;
  for target in select oid,relname,relrowsecurity from pg_class
    where relnamespace='gaon_trial_01'::regnamespace and relkind in ('r','p')
  loop
    if not target.relrowsecurity then raise exception 'Expected private tables'; end if;
    execute format('grant select on gaon_trial_01.%I to gaon_backup_reader',target.relname);
    if not exists(select from pg_policy where polrelid=target.oid and polname='archive_read') then
      execute format('create policy archive_read on gaon_trial_01.%I for select to gaon_backup_reader using (true)',target.relname);
    end if;
  end loop;
end
$backup$;
