-- Both pg_dump and the checkpoint respect RLS. Refuse to compare two
-- identically filtered snapshots when access is missing on even one table.
do $preflight$
begin
  if current_user <> 'gaon_backup_reader' or exists (
    select from pg_class c
    where c.relnamespace='gaon_trial_01'::regnamespace and c.relkind in ('r','p')
    and (not row_security_active(c.oid)
      or not has_table_privilege(c.oid,'SELECT')
      or exists (select from pg_policy where polrelid=c.oid and not polpermissive)
      or not exists (select from pg_policy where polrelid=c.oid and polname='archive_read'
        and polcmd='r' and polpermissive and polroles=array[current_user::regrole::oid]
        and pg_get_expr(polqual,polrelid)='true'))
  ) then raise exception 'Incomplete backup reader coverage'; end if;
end
$preflight$;
