#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
unset PGSERVICE PGDATABASE PGHOSTADDR PGOPTIONS
export PGHOST=$(mktemp -d /tmp/gaon.XXXXXXXX) PGUSER=postgres PGPORT=55487
export PGSERVICEFILE="$PGHOST/service"
initdb -D "$PGHOST/data" -U postgres -A trust >/dev/null
cleanup(){
  pg_ctl -D "$PGHOST/data" -m fast stop || return
  if [[ "$PGHOST" == /tmp/gaon.???????? ]]; then rm -rf -- "$PGHOST"; fi
}
trap cleanup EXIT
pg_ctl -D "$PGHOST/data" -l "$PGHOST/log" -o "-k $PGHOST -h '' -p $PGPORT" start
for d in pilot gaon_restore_drill gaon_restore_mismatch; do createdb "$d"; printf '[%s]\ndbname=%s\nhost=%s\nport=%s\n' "$d" "$d" "$PGHOST" "$PGPORT" >>"$PGSERVICEFILE"; done
export GNUPGHOME="$PGHOST/gpg" BACKUP_DIR="$PGHOST/archives" PGSERVICE=pilot
mkdir -m700 "$GNUPGHOME"
gpg --batch --pinentry-mode loopback --passphrase '' --quick-gen-key 'Test only <fixture@example.test>' rsa2048 encr 1d
export RECIPIENT=$(gpg --list-keys --with-colons |awk -F: '/^fpr/{print $10;exit}')
psql -X -v ON_ERROR_STOP=1 -c "create schema gaon_trial_01; create table gaon_trial_01.reports(id int primary key,owner_key text); create table gaon_trial_01.report_support(report_id int references gaon_trial_01.reports,reporter_key text); insert into gaon_trial_01.reports values (42,'synthetic1'); insert into gaon_trial_01.report_support values(42,'synthetic2'); create table public.sentinel(i int)"
mkdir -m700 "$BACKUP_DIR"
if bash hosted/ops/backup.sh --check; then exit 1; fi
touch -t 200001010000 "$BACKUP_DIR/gaon-20000101T000000Z.dump.gpg"
archive=$(bash hosted/ops/backup.sh)
test ! -e "$BACKUP_DIR/gaon-20000101T000000Z.dump.gpg"
bash hosted/ops/backup.sh --check
chmod 0644 "$BACKUP_DIR/$archive.checkpoint"
if bash hosted/ops/backup.sh --check; then exit 1; fi
chmod 0600 "$BACKUP_DIR/$archive.checkpoint"
touch -t 200001010000 "$BACKUP_DIR/$archive.checkpoint"
if bash hosted/ops/backup.sh --check; then exit 1; fi
touch "$BACKUP_DIR/$archive.checkpoint"
bash hosted/ops/backup.sh --check
PGHOSTADDR=192.0.2.1 bash hosted/ops/restore-drill.sh "$BACKUP_DIR/$archive"
export PGSERVICE=gaon_restore_drill
bash hosted/ops/restore.sh "$BACKUP_DIR/$archive"
test "$(psql -XAtc "select owner_key,reporter_key,to_regclass('public.sentinel') is null from gaon_trial_01.reports r join gaon_trial_01.report_support s on r.id=s.report_id")" = 'synthetic1|synthetic2|t'
if bash hosted/ops/restore.sh "$BACKUP_DIR/$archive"; then exit 1; fi
touch -t 200001010000 "$BACKUP_DIR/$archive"
if bash hosted/ops/backup.sh --check; then exit 1; fi
# An encrypted checkpoint from a different backup must fail even when the
# report and support counts are unchanged.
PGSERVICE=pilot psql -Xq -v ON_ERROR_STOP=1 -c "update gaon_trial_01.reports set owner_key='changed'"
mkdir -m700 "$PGHOST/second"
second=$(PGSERVICE=pilot BACKUP_DIR="$PGHOST/second" bash hosted/ops/backup.sh)
cp "$BACKUP_DIR/$archive.checkpoint" "$PGHOST/second/$second.checkpoint"
code=0
PGSERVICE=gaon_restore_mismatch bash hosted/ops/restore.sh "$PGHOST/second/$second" || code=$?
test "$code" = 5
code=0
bash hosted/ops/restore-drill.sh "$PGHOST/second/$second" || code=$?
test "$code" = 5
chmod 0755 "$BACKUP_DIR"
if bash hosted/ops/backup.sh; then exit 1; fi
export PGSERVICE=pilot
psql -Xq -v ON_ERROR_STOP=1 <<'SQL'
create role gaon_backup_reader login;
create role ordinary_client nologin;
alter table gaon_trial_01.reports enable row level security;
alter table gaon_trial_01.report_support enable row level security;
grant usage on schema gaon_trial_01 to ordinary_client;
grant select on all tables in schema gaon_trial_01 to ordinary_client;
\i hosted/ops/backup-access.sql
\i hosted/ops/backup-access.sql
set role ordinary_client;
do $$ begin
  if exists (select from gaon_trial_01.reports) then raise exception 'client read'; end if;
end $$;
SQL
printf '[gaon_backup]\ndbname=pilot\nuser=gaon_backup_reader\nhost=%s\nport=%s\n' "$PGHOST" "$PGPORT" >>"$PGSERVICEFILE"
export PGSERVICE=gaon_backup BACKUP_DIR="$PGHOST/scoped"
mkdir -m700 "$BACKUP_DIR"
test "$(psql -XAtc "select count(*) from gaon_trial_01.reports")" = 1
test "$(psql -XAtc "select has_table_privilege('gaon_trial_01.reports','UPDATE')")" = f
archive=$(bash hosted/ops/backup.sh)
bash hosted/ops/restore-drill.sh "$BACKUP_DIR/$archive"
PGSERVICE=pilot psql -Xq -v ON_ERROR_STOP=1 -c 'drop policy archive_read on gaon_trial_01.reports'
if bash hosted/ops/backup.sh; then exit 1; fi
echo PASS
