#!/usr/bin/env bash
# Four local databases. No HTTP listener, external sender or production configuration.
set -euo pipefail
umask 077
cd "$(dirname "$0")/../.."
unset PGSERVICE PGDATABASE PGHOSTADDR PGOPTIONS VERCEL VERCEL_ENV VERCEL_PROJECT_ID
unset GAON_TARGET GAON_VILLAGE GAON_GATEWAY_SECRET GAON_IMAGE_READS ISSUE_TOPIC_WARMUP
base=$PWD
PGHOST=$(mktemp -d /tmp/gaon.XXXXXXXX)
export PGHOST PGUSER=postgres PGPORT=55588 PGSERVICEFILE="$PGHOST/service"
initdb -D "$PGHOST/data" -U postgres -A trust -E UTF8 --locale=C >/dev/null
cleanup(){
  pg_ctl -D "$PGHOST/data" -m fast stop || return
  if [[ "$PGHOST" == /tmp/gaon.???????? ]]; then rm -rf -- "$PGHOST"; fi
}
trap cleanup EXIT
pg_ctl -D "$PGHOST/data" -l "$PGHOST/log" -o "-k $PGHOST -h '' -p $PGPORT" start
for db in pilot alpha beta restored; do
  createdb "$db"
  printf '[%s]\ndbname=%s\nhost=%s\nport=%s\n' "$db" "$db" "$PGHOST" "$PGPORT" >>"$PGSERVICEFILE"
done
for village in alpha beta; do
  mkdir "$PGHOST/$village"
  openssl genpkey -algorithm ED25519 -out "$PGHOST/$village.pem"
  node hosted/owner.mjs --create "$PGHOST/$village.key"
  bash hosted/prepare.sh "$PGHOST/$village" "$PGHOST/$village.pem" "$PGHOST/$village.key"
  ln -s "$base/../node_modules" "$PGHOST/$village/node_modules"
  openssl rand -hex 32 >"$PGHOST/$village.receipt"
  openssl rand -hex 32 >"$PGHOST/$village.gateway"
done
cp server/fixtures/fixture.jpg "$PGHOST/photo.jpg"
run_village() (
  local village=$1 db=$2 step=$3
  cd "$PGHOST/$village"
  export DATABASE_URL="postgresql://postgres@localhost:$PGPORT/$db?host=$PGHOST"
  export RECEIPT_SECRET=$(cat "../$village.receipt")
  if [[ "$db" != pilot ]]; then
    export GAON_VILLAGE=$village GAON_TARGET=staging VERCEL_PROJECT_ID="prj_$village"
    export GAON_GATEWAY_SECRET=$(cat "../$village.gateway")
  fi
  if [[ "$step" == seed || "$step" == bind ]]; then node setup.mjs || return 1; fi
  node --input-type=module - "$village" "$step" <<'JS'
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {randomUUID} from 'node:crypto';
import handler from './api/v1.mjs';
import {close} from './mobile/server/main.mjs';

const [name,step]=process.argv.slice(2);
const other=name==='alpha'?'beta':'alpha';
const read=path=>readFileSync('../'+path,'utf8').trim();
const login=password=>({email:'admin@pilot.local',password});
const access=read(name+'.gateway');
async function call(action, fields={}, token, status=200, gateway=access){
  const headers={'content-type':'application/json','x-gaon-access':gateway,
    'x-installation':'1'.repeat(64),'x-gaon-network':'2'.repeat(64),'x-issue-dispatch':'v1'};
  if(token)headers.authorization='Bearer '+token;
  const res={statusCode:200,setHeader(){},status(n){this.statusCode=n;return this;},
    end(bytes){this.data=bytes?JSON.parse(bytes):null;}};
  await handler({method:'POST',headers,body:{action,...fields}},res);
  assert.equal(res.statusCode,status,name+' '+action);
  return res.data;
}
async function exercise(){
  if (step==='swapped'){
    const foreign=JSON.parse(read(other+'.json'));
    await call('feed',{},null,503);
    await call('receipt',{key:foreign.key},null,503);
    await call('original',{ticket:foreign.ticket},foreign.token,503);
    return;
  }
  if (step==='new-write'){
    const key=randomUUID();
    const {ref,ticket,issueTopic}=await call('file',{key,ward:1,category:'water',
      description:'Synthetic post-cutover report',landmark:'Fictional school'});
    assert.ok(ref && ticket && issueTopic);
    writeFileSync('../new-write.json',JSON.stringify({key,ref,ticket,issueTopic}));
    return;
  }
  if (step==='recover' || step==='excluded'){
    const recent=JSON.parse(read('new-write.json'));
    const own=JSON.parse(read(name+'.json'));
    assert.deepEqual(await call('receipt',{key:recent.key}),step==='recover'?{ref:recent.ref}:{});
    const feed=await call('feed',{mine:true,activity:true});
    assert.equal(feed.items.some(x=>x.ticket===recent.ticket),step==='recover');
    assert.equal(feed.activity.some(x=>x.ticket===recent.ticket && x.topic===recent.issueTopic),step==='recover');
    assert.equal((await call('original',{ticket:own.ticket},own.token)).image,own.image);
    return;
  }
  if (step==='seed'){
    const {token}=await call('login',login(read(name+'.key')));
    const key=randomUUID();
    const {ticket,ref,issueTopic}=await call('file',{key,ward:1,category:'water',
      description:'Synthetic water report '+name,landmark:'Fictional school',
      photo:readFileSync('../photo.jpg').toString('base64')});
    const {image}=await call('original',{ticket},token);
    assert.ok(image);
    const approved=await call('approve',{ticket,version:1,publicDescription:'Synthetic report '+name},token);
    assert.deepEqual(approved._issueDispatch.topics,[issueTopic]);
    writeFileSync('../'+name+'.json',JSON.stringify({token,key,ticket,ref,issueTopic,image}));
  }
  const own=JSON.parse(read(name+'.json'));
  assert.deepEqual(await call('receipt',{key:own.key}),{ref:own.ref});
  assert.equal((await call('original',{ticket:own.ticket},own.token)).image,own.image);
  const feed=await call('feed',{mine:true,activity:true});
  assert.deepEqual(feed.items.map(x=>x.ticket),[own.ticket]);
  assert.deepEqual(feed.activity.map(x=>x.topic),[own.issueTopic]);
  if (step==='verify'){
    const foreign=JSON.parse(read(other+'.json'));
    assert.notEqual(own.issueTopic,foreign.issueTopic);
    await call('init',{},null,403,read(other+'.gateway'));
    await call('login',login(read(other+'.key')),null,401);
    await call('queue',{},foreign.token,401);
    await call('original',{ticket:foreign.ticket},own.token,404);
    assert.deepEqual(await call('receipt',{key:foreign.key}),{});
    const rows=await call('feed',{village:other});
    assert.deepEqual(rows.items.map(x=>x.description),['Synthetic report '+name]);
  }
}
try {await exercise();} finally {await close();}
JS
)
run_village alpha pilot seed
run_village beta beta seed
bash hosted/copy-schema.sh pilot alpha
run_village alpha alpha bind
if run_village beta alpha bind 2>/dev/null; then echo 'Cross-binding allowed'; exit 1; fi
run_village alpha beta swapped
run_village beta alpha swapped
run_village alpha alpha verify
run_village beta beta verify
# Simulate routing back before reopening writes. No copy in the reverse direction.
run_village alpha pilot rollback
echo 'Two-village separation, migration and pre-write rollback passed'

# After writes, the old pilot is stale. Rebuild from the frozen current
# database into a fresh target with the same village binding.
run_village alpha alpha new-write
run_village alpha pilot excluded
run_village beta beta excluded
bash hosted/copy-schema.sh alpha restored
run_village alpha restored recover
run_village beta restored swapped
echo 'Post-write recovery preserved the new report and village boundary'
