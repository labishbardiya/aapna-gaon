#!/usr/bin/env bash
# Use private libpq service entries. Quiesce writes and retries before starting.
set -euo pipefail
export PGCONNECT_TIMEOUT=10
source_service=${1:?source service}
target_service=${2:?empty destination service}
[[ "$source_service" != "$target_service" && "$source_service" =~ ^[a-zA-Z0-9_-]+$ && "$target_service" =~ ^[a-zA-Z0-9_-]+$ ]] || exit 2
query() { PGSERVICE="$1" psql -XAtq -v ON_ERROR_STOP=1; }
[[ $(query "$target_service" <<<"select to_regnamespace('gaon_trial_01') is null") == t ]] || exit 3
counts() {
  query "$1" <<'SQL'
select format('select %L,count(*) from %I.%I',tablename,schemaname,tablename)
  from pg_tables where schemaname='gaon_trial_01' order by tablename
\gexec
SQL
}
before=$(counts "$source_service")
[[ -n "$before" ]] || exit 4
PGSERVICE="$source_service" pg_dump -Fc -n gaon_trial_01 --no-blobs --no-owner --no-privileges |
  PGSERVICE="$target_service" pg_restore --dbname="service=$target_service" --single-transaction --no-owner --no-privileges
after=$(counts "$target_service")
[[ "$before" == "$after" && "$after" == "$(counts "$source_service")" ]] || exit 5
echo 'Schema copied and row counts matched. Verify ownership before promotion.'
