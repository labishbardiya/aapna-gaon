#!/usr/bin/env bash
# Trusted archives only. Run as a disposable unprivileged OS user.
set -euo pipefail
umask 077
ops=$(cd "$(dirname "$0")" && pwd)
archive=${1:?absolute path to encrypted backup}
[[ "$archive" == /* && -f "$archive" && -f "$archive.checkpoint" ]] || exit 2
for name in "${!PG@}"; do unset "$name"; done
dir=$(mktemp -d /tmp/gaon-drill.XXXXXXXX)
export PGHOST="$dir" PGUSER=postgres PGPORT=55489 PGSERVICEFILE="$dir/service"
cleanup(){
  if [[ -f "$dir/data/postmaster.pid" ]]; then
    pg_ctl -D "$dir/data" -m fast -w stop >/dev/null || exit 6
  fi
  [[ "$dir" == /tmp/gaon-drill.???????? ]] && rm -rf -- "$dir"
}
trap cleanup EXIT
SECONDS=0
initdb -D "$dir/data" -U postgres -A trust >/dev/null
pg_ctl -D "$dir/data" -l "$dir/log" -o "-k $dir -h '' -p $PGPORT" -w start >/dev/null
createdb gaon_restore_drill
psql -Xq -v ON_ERROR_STOP=1 -d gaon_restore_drill -c 'create role gaon_backup_reader nologin'
printf '[gaon_restore_drill]\ndbname=gaon_restore_drill\nhost=%s\nport=%s\n' "$dir" "$PGPORT" >"$PGSERVICEFILE"
PGSERVICE=gaon_restore_drill bash "$ops/restore.sh" "$archive"
printf 'Restore and verification took %s seconds.\n' "$SECONDS"
if (( SECONDS > 7200 )); then echo 'Restore exceeded two hours' >&2; exit 7; fi
