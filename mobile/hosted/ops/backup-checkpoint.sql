-- Run in the same snapshot as pg_dump. Never emit individual row values.
set local timezone='UTC';
set local datestyle='ISO, YMD';
set local bytea_output='hex';
\if :{?restricted}
\else
\set restricted 0
\endif
\if :restricted
set local row_security=on;
\else
set local row_security=off;
\endif
select format($query$
  select %L,count(*),encode(sha256(coalesce(string_agg(d,''::bytea order by d),''::bytea)),'hex')
  from (select sha256(convert_to(to_jsonb(r)::text,'UTF8')) d from %I.%I r) hashed
$query$,tablename,schemaname,tablename)
from pg_tables where schemaname='gaon_trial_01' order by tablename collate "C"
\gexec
