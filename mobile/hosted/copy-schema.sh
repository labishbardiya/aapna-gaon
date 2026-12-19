#!/usr/bin/env bash
# Use private libpq service entries. Quiesce writes and retries before starting.
set -euo pipefail
export PGCONNECT_TIMEOUT=10
source_service=${1:?source service}
target_service=${2:?empty destination service}
[[ "$source_service" != "$target_service" && "$source_service" =~ ^[a-zA-Z0-9_-]+$ && "$target_service" =~ ^[a-zA-Z0-9_-]+$ ]] || exit 2
query() { PGSERVICE="$1" psql -XAtq -v ON_ERROR_STOP=1; }
# Verification keeps values and per-row checksums inside PostgreSQL. Order by
# binary digest to make the result independent of insertion order and locale.
snapshot() {
  query "$1" <<'SQL'
begin isolation level repeatable read read only;
set local timezone='UTC';
set local datestyle='ISO, YMD';
set local bytea_output='hex';
set local row_security=off;
select format($query$
  select 'table',%L,count(*),encode(sha256(coalesce(string_agg(d,''::bytea order by d),''::bytea)),'hex')
  from (select sha256(convert_to(to_jsonb(r)::text,'UTF8')) d from %I.%I r) hashed
$query$,tablename,schemaname,tablename)
from pg_tables where schemaname='gaon_trial_01' order by tablename collate "C"
\gexec
select format('select ''sequence'',%L,last_value,is_called from %I.%I',sequencename,schemaname,sequencename)
from pg_sequences where schemaname='gaon_trial_01' order by sequencename collate "C"
\gexec
commit;
SQL
}
[[ $# == 2 || ( $# == 3 && "$3" == --verify-only ) ]] || exit 2
if [[ $# == 2 ]]; then
  [[ $(query "$target_service" <<<"select to_regnamespace('gaon_trial_01') is null") == t ]] || exit 3
fi
before=$(snapshot "$source_service")
[[ "$before" == table\|* ]] || exit 4
if [[ $# == 2 ]]; then
  PGSERVICE="$source_service" pg_dump -Fc -n gaon_trial_01 --no-blobs --no-owner --no-privileges |
    PGSERVICE="$target_service" pg_restore --dbname="service=$target_service" --single-transaction --no-owner --no-privileges
fi
after=$(snapshot "$target_service")
current=$(snapshot "$source_service")
if [[ "$before" != "$after" || "$after" != "$current" ]]; then
  echo 'Migration verification failed. Keep traffic on the source.' >&2
  exit 5
fi
echo 'Schema counts, row contents and sequence positions matched. Verify receipt and session access before promotion.'
