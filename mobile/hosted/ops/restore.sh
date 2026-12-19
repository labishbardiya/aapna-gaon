#!/usr/bin/env bash
set -euo pipefail
umask 077
: "${PGSERVICE:?set a disposable restore service}"
[[ "$PGSERVICE" =~ ^gaon_restore_[a-z0-9_]+$ ]] || exit 2
[[ $(psql -XAtq -v ON_ERROR_STOP=1 -c "select to_regnamespace('gaon_trial_01') is null") == t ]] || exit 3
ops=$(cd "$(dirname "$0")" && pwd)
expected=$(gpg --batch --decrypt "${1:?encrypted archive}.checkpoint")
[[ -n "$expected" ]] || exit 4
# Verify integrity before piping any DDL. Only operate on trusted archives.
gpg --batch --decrypt --output - "${1:?encrypted archive}" >/dev/null
gpg --batch --decrypt "$1" |
  pg_restore --single-transaction --no-owner --no-privileges --dbname="service=$PGSERVICE"
psql -X -v ON_ERROR_STOP=1 <<'SQL'
select count(*) as reports, count(owner_key) as owned_reports from gaon_trial_01.reports;
select count(*) as support_links from gaon_trial_01.report_support;
do $$ begin
  if exists(select from gaon_trial_01.report_support s left join gaon_trial_01.reports r on r.id=s.report_id
    where r.id is null or s.reporter_key is null) then raise exception 'Broken support ownership'; end if;
end $$;
SQL

actual=$(psql -XAtq -v ON_ERROR_STOP=1 -1 -f "$ops/backup-checkpoint.sql")
if [[ "$expected" != "$actual" ]]; then
  echo "Checkpoint mismatch. Discard this isolated restore." >&2
  exit 5
fi
echo "All restored table counts and row digests match."
