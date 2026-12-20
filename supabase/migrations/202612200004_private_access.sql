-- Dedicated application schema. Only the backend owner serves client requests.
-- RLS has no client policies, so accidental table grants still deny row access.
do $private$
declare
  relation record;
  grantee text;
begin
  for relation in
    select relname from pg_class
    where relnamespace = 'mysociety'::regnamespace and relkind in ('r','p')
      and not relrowsecurity
  loop
    execute format('alter table mysociety.%I enable row level security', relation.relname);
  end loop;
  for grantee in
    select 'PUBLIC' union all
    select quote_ident(rolname) from pg_roles where rolname in ('anon','authenticated')
  loop
    execute format('revoke all on schema mysociety from %s', grantee);
    execute format('revoke all on all tables in schema mysociety from %s', grantee);
    execute format('revoke all on all sequences in schema mysociety from %s', grantee);
    execute format('revoke all on all functions in schema mysociety from %s', grantee);
  end loop;
end
$private$;
