#!/usr/bin/env bash
# Entirely synthetic rehearsal, isolated from inherited libpq service settings.
set -euo pipefail
cd "$(dirname "$0")/.."
unset PGSERVICE PGDATABASE PGHOSTADDR PGOPTIONS
PGHOST=$(mktemp -d /tmp/gaon.XXXXXXXX)
export PGHOST PGUSER=postgres PGPORT=55489 PGSERVICEFILE="$PGHOST/service"
initdb -D "$PGHOST/data" -U postgres -A trust -E UTF8 --locale=C >/dev/null
cleanup() {
  pg_ctl -D "$PGHOST/data" -m fast stop || return
  if [[ "$PGHOST" == /tmp/gaon.???????? ]]; then rm -rf -- "$PGHOST"; fi
}
trap cleanup EXIT
pg_ctl -D "$PGHOST/data" -l "$PGHOST/log" -o "-k $PGHOST -h '' -p $PGPORT" start
for db in pilot isolated; do
  createdb "$db"
  printf '[%s]\ndbname=%s\nhost=%s\nport=%s\n' "$db" "$db" "$PGHOST" "$PGPORT" >>"$PGSERVICEFILE"
done
psql -Xq -v ON_ERROR_STOP=1 pilot <<'SQL'
create table public.unrelated(id int);
create schema gaon_trial_01;
create table gaon_trial_01.reports(id serial primary key, owner_key text, image bytea, created timestamptz default now());
insert into gaon_trial_01.reports(owner_key,image) values ('synthetic','fictional');
create table gaon_trial_01.report_support(report_id int references gaon_trial_01.reports, reporter_key text);
insert into gaon_trial_01.report_support values(1,'another');
SQL
bash copy-schema.sh pilot isolated
[[ $(psql -XAtq isolated -c "select to_regclass('public.unrelated') is null") == t ]]
if bash copy-schema.sh pilot isolated; then exit 1; fi
verify() { bash copy-schema.sh pilot isolated --verify-only; }
expect_mismatch() {
  local code=0
  verify || code=$?
  if [[ $code != 5 ]]; then echo "Expected verification mismatch, got $code"; exit 1; fi
}
verify
psql -Xq isolated -c "update gaon_trial_01.reports set owner_key='wrong'"
expect_mismatch
psql -Xq isolated -c "update gaon_trial_01.reports set owner_key='synthetic', image='changed'"
expect_mismatch
psql -Xq isolated -c "update gaon_trial_01.reports set image='fictional'"
verify
psql -Xq isolated -c 'alter sequence gaon_trial_01.reports_id_seq restart with 99'
expect_mismatch
echo "Migration rehearsal passed"
