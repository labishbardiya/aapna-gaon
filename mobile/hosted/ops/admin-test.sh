#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
unset PGSERVICE PGHOSTADDR PGOPTIONS
base=$PWD
export PGHOST=$(mktemp -d /tmp/gaon.XXXXXXXX) PGUSER=postgres PGPORT=55587 PGDATABASE=postgres
initdb -D "$PGHOST/data" -U postgres -A trust -E UTF8 --locale=C >/dev/null
cleanup(){
  pg_ctl -D "$PGHOST/data" -m fast stop || return
  if [[ "$PGHOST" == /tmp/gaon.???????? ]]; then rm -rf -- "$PGHOST"; fi
}
trap cleanup EXIT
pg_ctl -D "$PGHOST/data" -l "$PGHOST/log" -o "-k $PGHOST -h '' -p $PGPORT" start
export DATABASE_URL="postgresql://postgres@localhost:$PGPORT/postgres?host=$PGHOST"
export RECEIPT_SECRET=$(openssl rand -hex 32)
mkdir "$PGHOST/build"
openssl genpkey -algorithm ED25519 -out "$PGHOST/test.pem"
bash hosted/prepare.sh "$PGHOST/build" "$PGHOST/test.pem"
ln -s "$base/../node_modules" "$PGHOST/build/node_modules"
export OPS="$base/hosted"
cd "$PGHOST/build"
node setup.mjs
node setup.mjs
node --input-type=module <<'JS'
import {execFileSync} from 'node:child_process';
import {randomUUID} from 'node:crypto';
import {readFileSync} from 'node:fs';
import assert from 'node:assert/strict';
import pg from 'pg';
import {login,admin} from './pilot-session.mjs';
const db=new pg.Client({connectionString:process.env.DATABASE_URL});
await db.connect();
const run=(file,...args)=>execFileSync(process.execPath,[process.env.OPS+'/'+file+'.mjs',...args]);
const first=randomUUID(),second=randomUUID();
const signIn=async file=>'Bearer '+(await login(db,{email:'admin@pilot.local',password:readFileSync(file,'utf8')})).token;
for(const id of [first,second]) {
  run('owner','--create',id);
  run('admin','create',id,id);
}
const one=await signIn(first),two=await signIn(second);
assert.equal(await admin(db,one),first);
assert.equal(await admin(db,two),second);
run('owner','--create','replacement');
run('admin','rotate',first,'replacement');
await assert.rejects(admin(db,one));
await assert.rejects(signIn(first));
const next=await signIn('replacement');
run('admin','revoke',first);
await assert.rejects(admin(db,next));
await assert.rejects(signIn('replacement'));
assert.equal(await admin(db,two),second);
await db.query("update gaon_trial_01.mobile_sessions set expires_at=now()-interval '1 second'");
await assert.rejects(admin(db,two));
await db.end();
console.log('Admin separation, rotation, revocation and expiry passed');
JS
# Pin two disposable databases. Swapped app configuration must fail on setup.
export GAON_VILLAGE=alpha GAON_TARGET=staging VERCEL_PROJECT_ID=prj_alpha
export GAON_GATEWAY_SECRET=$(openssl rand -hex 32)
node setup.mjs
export GAON_VILLAGE=beta VERCEL_PROJECT_ID=prj_beta
if node setup.mjs 2>/dev/null; then exit 1; fi
createdb beta
export DATABASE_URL="postgresql://postgres@localhost:$PGPORT/beta?host=$PGHOST"
export RECEIPT_SECRET=$(openssl rand -hex 32)
export GAON_GATEWAY_SECRET=$(openssl rand -hex 32)
node setup.mjs
test "$(psql beta -XAtc 'select count(*) from gaon_trial_01.owner_login')" = 0
test "$(psql postgres -XAtc 'select count(*) from gaon_trial_01.owner_login')" = 1
echo 'Database separation passed'
# Keep beta's application configuration but point its runtime at alpha.
# Setup is deliberately skipped to model a changed connection string.
export DATABASE_URL="postgresql://postgres@localhost:$PGPORT/postgres?host=$PGHOST"
node --input-type=module <<'JS'
import assert from 'node:assert/strict';
import handler from './api/v1.mjs';
import {close} from './mobile/server/main.mjs';
const res={statusCode:200,setHeader(){},end(){}};
try {
  await handler({method:'POST',headers:{'content-type':'application/json',
    'x-installation':'1'.repeat(64),'x-gaon-access':process.env.GAON_GATEWAY_SECRET},
    body:{action:'init'}},res);
  assert.equal(res.statusCode,503);
} finally { await close(); }
JS
echo 'Runtime database swap refused'
# The operator CLI must also refuse an alpha-pinned database behind beta's config.
node "$OPS/owner.mjs" --create "$PGHOST/admin-probe.key"
if node "$OPS/admin.mjs" create "00000000-0000-4000-8000-000000000001" "$PGHOST/admin-probe.key" 2>/dev/null; then
  echo 'Admin CLI bypassed deployment binding' >&2
  exit 1
fi
echo 'Admin CLI refuses a foreign deployment'
# Image migration and audit must also refuse a target pinned to another village.
export GAON_COPY_IMAGES=yes GAON_AUDIT_IMAGES=yes
if node "$OPS/images.mjs" 2>/dev/null; then
  echo 'Image migration bypassed the deployment binding' >&2
  exit 1
fi
if node "$OPS/image-audit.mjs" 2>/dev/null; then
  echo 'Image audit bypassed the deployment binding' >&2
  exit 1
fi
unset GAON_COPY_IMAGES GAON_AUDIT_IMAGES
echo 'Image tools refuse a foreign deployment'
