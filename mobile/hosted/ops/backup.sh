#!/usr/bin/env bash
# Use a dedicated private mount and one database per directory.
set -euo pipefail
umask 077
: "${BACKUP_DIR:?missing directory}"
[[ "$BACKUP_DIR" = /* && "$BACKUP_DIR" != / && ! -L "$BACKUP_DIR" ]] || exit 2
ops=$(cd "$(dirname "$0")" && pwd)
cd "$BACKUP_DIR"
[[ "$(find . -maxdepth 0 -type d -user "$(id -un)" -perm 0700 -print)" == . ]] || {
  echo "Private mode 0700 backup directory required" >&2
  exit 2
}
if [[ ${1:-} == --check ]]; then
  for archive in gaon-????????T??????Z.dump.gpg; do
    # Require both halves to be recent private files owned by the backup user.
    if [[ $(find "$archive" "$archive.checkpoint" -maxdepth 0 -type f -size +0c \
        -user "$(id -un)" -perm 0600 -mmin -1500 -print 2>/dev/null | wc -l) -eq 2 ]]; then
      exit 0
    fi
  done
  echo "No complete backup in the past 25 hours" >&2
  exit 1
fi
[[ $# == 0 ]] || exit 2
: "${PGSERVICE:?missing database service}" "${RECIPIENT:?missing full GPG fingerprint}"
[[ "$RECIPIENT" =~ ^[[:xdigit:]]{40}$ ]] || exit 2
export PGCONNECT_TIMEOUT=15
archive="gaon-$(date -u +%Y%m%dT%H%M%SZ).dump.gpg"
tmp=$(mktemp -d .pending.XXXXXXXX)
trap 'rm -f "$tmp/archive" "$tmp/checkpoint"; rmdir "$tmp"' EXIT
export GAON_DUMP="$PWD/$tmp/archive" RECIPIENT
# Hold the exporting transaction open until pg_dump finishes. The SQL and
# shell command are fixed, with no service names interpolated into SQL.
flags=(-v restricted=0)
if [[ "$PGSERVICE" == gaon_backup ]]; then
  flags=(-v restricted=1)
  export GAON_PREFLIGHT="$ops/backup-preflight.sql"
  export GAON_EXPORT_FLAGS="--enable-row-security --inserts --rows-per-insert=50"
else
  export GAON_EXPORT_FLAGS=""
fi
psql -XAtq -v ON_ERROR_STOP=1 "${flags[@]}" -f - -f "$ops/backup-checkpoint.sql" -c 'commit' <<'SQL' |
begin isolation level repeatable read read only;
\if :restricted
\getenv preflight GAON_PREFLIGHT
\i :preflight
\endif
select pg_export_snapshot() as snapshot \gset
\setenv GAON_SNAPSHOT :snapshot
\! bash -eo pipefail -c 'pg_dump $GAON_EXPORT_FLAGS --snapshot="$GAON_SNAPSHOT" --no-owner --no-privileges --no-blobs -Fc -n gaon_trial_01 | gpg --batch --no-auto-key-locate --trust-model always --recipient "$RECIPIENT" --encrypt >"$GAON_DUMP"'
\if :SHELL_ERROR
  rollback;
  do $$ begin raise exception 'Encrypted export failed'; end $$;
\endif
SQL
  gpg --batch --no-auto-key-locate --trust-model always --recipient "$RECIPIENT" --encrypt >"$tmp/checkpoint"
test -s "$tmp/archive"
test -s "$tmp/checkpoint"
ln "$tmp/checkpoint" "$archive.checkpoint"
ln "$tmp/archive" "$archive"
# Retain 14 days. Prune only after successful publication of both files.
find . -maxdepth 1 -type f \( -name 'gaon-????????T??????Z.dump.gpg' -o -name 'gaon-????????T??????Z.dump.gpg.checkpoint' \) -mmin +20160 -delete
echo "$archive"
