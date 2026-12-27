#!/usr/bin/env bash
# Runs only on loopback with temporary, synthetic data.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="/opt/homebrew/bin:/opt/homebrew/opt/postgresql@17/bin:$PATH"
for tool in node initdb pg_ctl createdb psql openssl; do command -v "$tool" >/dev/null || { echo "Missing $tool"; exit 1; }; done
if [[ ! -d node_modules ]]; then npm ci; fi
mode=${1:-pilot}
export PGHOST=$(mktemp -d /tmp/gaon.XXXXXXXX) PGPORT=55344 PGUSER=postgres PGDATABASE=gaon_mobile_pilot
export PGDATA="$PGHOST/data"
unset PGSERVICE PGHOSTADDR PGOPTIONS
shutdown_pilot(){
  if [[ -n "${api_pid:-}" ]]; then kill "$api_pid" 2>/dev/null || true; fi
  if [[ -n "${auth_pid:-}" ]]; then kill "$auth_pid" 2>/dev/null || true; fi
  if [[ -f "$PGDATA/postmaster.pid" ]]; then pg_ctl -D "$PGDATA" -m fast stop || return; fi
  if [[ "$PGHOST" == /tmp/gaon.???????? ]]; then rm -rf -- "$PGHOST"; fi
}
trap shutdown_pilot EXIT
trap 'exit 0' INT TERM
if [[ "$mode" == test || "$mode" == lost-found-test ]]; then PGDATABASE=gaon_mobile_test; fi
initdb -D "$PGDATA" -U postgres -A trust -E UTF8 --locale=C >/dev/null
pg_ctl -D "$PGDATA" -l "$PGHOST/database.log" -o "-k $PGHOST -h '' -p $PGPORT" start
createdb "$PGDATABASE"
for migration in supabase/migrations/*.sql mobile/server/fixtures/seed.sql; do psql -Xq -v ON_ERROR_STOP=1 -f "$migration"; done
export DATABASE_URL="postgresql://postgres@localhost:$PGPORT/$PGDATABASE?host=$PGHOST"
export RECEIPT_SECRET=$(openssl rand -hex 32)
if [[ "$mode" == load ]]; then node mobile/server/load.mjs; exit; fi
if [[ "$mode" == test ]]; then node --test mobile/server/test.mjs; exit; fi
if [[ "$mode" == lost-found-test ]]; then
  export SUPABASE_URL=http://127.0.0.1:39990 SUPABASE_PUBLISHABLE_KEY=local-only
  export PILOT_PASSWORD=$(openssl rand -hex 16)
  export HOST=127.0.0.1 PORT=3280
  node mobile/server/pilot-auth.mjs &
  auth_pid=$!
  node mobile/server/main.mjs &
  api_pid=$!
  node --input-type=module -e "import sharp from 'sharp'; await sharp({create:{width:64,height:48,channels:3,background:'#177e56'}}).png().toFile(process.env.PGHOST+'/item.png')"
  sleep 1
  kill -0 "$auth_pid" "$api_pid"
  (cd mobile && flutter test --no-pub -r expanded --dart-define=API_URL=http://127.0.0.1:3280/v1 e2e/lost_found_test.dart)
  exit
fi
psql -Xq -v ON_ERROR_STOP=1 -f mobile/server/fixtures/sample-reports.sql
psql -Xq -v ON_ERROR_STOP=1 -f mobile/server/preview.sql
export SUPABASE_URL=http://127.0.0.1:39990 SUPABASE_PUBLISHABLE_KEY=local-only HOST=127.0.0.1 PORT=3280
export PILOT_PASSWORD=$(openssl rand -hex 6)
node mobile/server/pilot-auth.mjs &
auth_pid=$!
node mobile/server/main.mjs &
api_pid=$!
sleep 1
kill -0 "$auth_pid" "$api_pid"
echo "Synthetic pilot only. Data is temporary. Stop with Ctrl+C."
echo "Admin login is admin@demo.example with password $PILOT_PASSWORD"
if [[ -n "${ANDROID_SERIAL:-}" ]]; then
  adb -s "$ANDROID_SERIAL" reverse tcp:3280 tcp:3280
  if [[ -n "${APK:-}" ]]; then
    adb -s "$ANDROID_SERIAL" install -r "$APK"
    adb -s "$ANDROID_SERIAL" shell am start -S -n in.aapnogaon.mobile/.MainActivity
  fi
fi
wait "$api_pid"
