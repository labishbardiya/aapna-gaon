// Hard-coded staging origin. Never accept a caller-specified target or redirects.
import {readFileSync} from 'node:fs';
import {randomBytes,randomUUID} from 'node:crypto';
import assert from 'node:assert/strict';

const secret=readFileSync(process.argv[2],'utf8').trim();
const password=readFileSync(process.argv[3],'utf8').trim();
const [owner,helper,other,admin]=Array.from({length:4},()=>randomBytes(32).toString('hex'));
let token;
async function call(who,action,body={},status=200){
  const r=await fetch('https://aapna-gaon-gateway-staging.vercel.app/api/v1',{
    method:'POST',redirect:'error',signal:AbortSignal.timeout(30000),
    headers:{'content-type':'application/json','x-installation':who||other,
      ...(who?{'x-gaon-test':secret}:{}),
      ...(who===admin&&token?{authorization:'Bearer '+token}:{})},
    body:JSON.stringify({action,...body}),
  });
  assert.equal(r.status,status,action+' status '+r.status);
  const data=await r.json();
  assert.ok(!Object.hasOwn(data,'_issueDispatch'));
  return data;
}
await call(null,'init',{},403);
const init=await call(other,'init');
assert.ok(init.wards.length>0);
console.log('Private staging gateway and API reachable');
token=(await call(admin,'login',{email:'admin@pilot.local',password})).token;
assert.ok(token);
let id;
try {
  const request={kind:'need',title:'O+',person:'Synthetic',place:'Synthetic',phone:'0000000000',
    consent:true,publishGroup:true,submissionKey:randomUUID()};
  id=(await call(owner,'submitEntry',request)).id;
  assert.ok(id);
  assert.ok((await call(other,'feed')).bloodRequests.some(row=>row.id===id));
  await call(helper,'offerBlood',{id,phone:'1111111111',consent:true});
  const offers=async who=>(await call(who,who===admin?'boardAdmin':'board',{section:'blood'})).items.find(x=>x.id===id).offers;
  assert.deepEqual(await offers(other),[]);
  const [offer]=await offers(owner);
  assert.equal(offer.phone,null);
  assert.equal((await offers(admin))[0].phone,'1111111111');
  const pair={id,offer:offer.id};
  const news=async who=>(await call(who,'feed',{mine:true,activity:true})).offerUpdates.find(x=>x.ticket===offer.id);
  assert.equal((await news(owner)).event,'OFFER');
  assert.equal(await news(other),undefined);
  await call(admin,'shareOffer',pair,409);
  await call(owner,'acceptOffer',{...pair,consent:true});
  await call(helper,'matchContact',pair,403);
  await call(admin,'shareOffer',pair);
  assert.equal((await news(helper)).event,'SHARED');
  assert.equal((await call(helper,'matchContact',pair)).phone,'0000000000');
  assert.equal((await call(owner,'matchContact',pair)).phone,'1111111111');
  await call(other,'matchContact',pair,404);
  await call(helper,'withdrawOffer',pair);
  await call(owner,'matchContact',pair,404);
  console.log('Feed, offer, notification records, consent, contact isolation and revocation passed');
}finally{
  if(id)await call(owner,'withdrawEntry',{id,state:'closed'});
  await call(admin,'logout');
}
