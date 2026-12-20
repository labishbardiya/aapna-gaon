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
psql -Xq -v ON_ERROR_STOP=1 <<'SQL'
create role anon nologin;
create role authenticated nologin;
grant usage on schema gaon_trial_01 to anon, authenticated;
grant select on all tables in schema gaon_trial_01 to anon, authenticated;
SQL
node setup.mjs
psql -Xq -v ON_ERROR_STOP=1 <<'SQL'
begin;
do $$
begin
  if exists (select from pg_class where relnamespace='gaon_trial_01'::regnamespace
             and relkind in ('r','p') and not relrowsecurity)
     or exists (select from pg_policies where schemaname='gaon_trial_01')
     or not exists (select from gaon_trial_01.staff_members)
  then raise exception 'Expected private tables with seeded staff'; end if;
  if exists (select from pg_roles where rolname in ('anon','authenticated') and
    (has_schema_privilege(oid,'gaon_trial_01','USAGE') or
     has_table_privilege(oid,'gaon_trial_01.staff_members','SELECT')))
  then raise exception 'Client grants still present'; end if;
end $$;
grant usage on schema gaon_trial_01 to authenticated;
grant select on gaon_trial_01.staff_members to authenticated;
set local role authenticated;
do $$ begin
  if exists (select from gaon_trial_01.staff_members)
  then raise exception 'Client role saw staff rows'; end if;
end $$;
rollback;
SQL
node --input-type=module <<'JS'
import {execFileSync} from 'node:child_process';
import {randomUUID} from 'node:crypto';
import {readFileSync} from 'node:fs';
import assert from 'node:assert/strict';
import pg from 'pg';
import {login,admin,changePassword} from './pilot-session.mjs';
const db=new pg.Client({connectionString:process.env.DATABASE_URL});
await db.connect();
const run=(file,...args)=>execFileSync(process.execPath,[process.env.OPS+'/'+file+'.mjs',...args]);
const first=randomUUID(),second='a307d15d-0836-4ed7-a266-b903d96d01c5';
const signIn=async file=>'Bearer '+(await login(db,{email:'admin@pilot.local',password:readFileSync(file,'utf8')})).token;
for(const id of [first,second]) {
  run('owner','--create',id);
  if(id===first) run('admin','create',id,id);
  else {
    run('owner','--stage',id);
    execFileSync(process.execPath,['setup.mjs']);
  }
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
const pool=new pg.Pool({connectionString:process.env.DATABASE_URL});
const old=readFileSync(second,'utf8');
const newPassword='New test passphrase '+randomUUID();
const change=(currentPassword,password)=>changePassword(pool,second,{currentPassword,newPassword:password},two);
await assert.rejects(change(old,'short'));
await assert.rejects(change('incorrect password',newPassword));
await assert.rejects(change(old,old));
const another=await signIn(second);
await db.query("insert into gaon_trial_01.access_codes(code_hash,user_id,expires_at) values('fixture',$1,now()+interval '1 min')",[second]);
await change(old,newPassword);
await assert.rejects(admin(db,another));
await assert.rejects(admin(db,two));
await assert.rejects(signIn(second));
assert.equal((await db.query('select user_id from gaon_trial_01.access_codes where user_id=$1',[second])).rowCount,0);
execFileSync(process.execPath,['setup.mjs']);
await assert.rejects(signIn(second));
const fresh='Bearer '+(await login(db,{email:'admin@pilot.local',password:newPassword})).token;
assert.equal(await admin(db,fresh),second);
await pool.end();
await db.query("update gaon_trial_01.mobile_sessions set expires_at=now()-interval '1 second'");
await assert.rejects(admin(db,fresh));
await db.end();
console.log('Admin separation, rotation, revocation and expiry passed');
JS
# Pin two disposable databases. Swapped app configuration must fail on setup.
node --input-type=module -e "import fs from 'node:fs';const p='public-key.json';const k=JSON.parse(fs.readFileSync(p));delete k.ownerHash;fs.writeFileSync(p,JSON.stringify(k))"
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
