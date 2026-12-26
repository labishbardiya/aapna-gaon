import { test } from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { randomBytes, randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { pilotAuth } from './pilot-auth.mjs';
import { server, close } from './main.mjs';
import { rank } from './match.mjs';

test('cross-script feed search uses only published text', () => {
  const hindi = { description: 'रमेश शर्मा', landmark: 'सीता' };
  const latin = { description: 'Rajesh Kumar' };
  assert.deepEqual(rank('ramesh sharma', [hindi, latin], true), [hindi]);
  assert.deepEqual(rank('राजेश कुमार', [hindi, latin], true), [latin]);
  assert.deepEqual(rank('Seeta', [hindi, latin], true), []);
});
test('Hindi and Hinglish match English without forcing a duplicate', () => {
  const list = [
    { description: 'Water pipeline broken near government school' },
    { description: 'Dirty drain by temple' },
  ];
  for (const t of ['स्कूल के पास पानी की पाइप टूट गई है', 'school ke paas paani ki pipe tut gayi'])
    assert.deepEqual(rank(t, list), [list[0]]);
  assert.deepEqual(rank('Streetlight near market', list), []);
});
test('matching uses the public landmark across languages and ignores private locations',()=>{
  const school={description:'Water pipeline broken near school',place:'School gate'};
  const temple={description:'No water supply near temple',landmark:'School gate'};
  for(const query of ['water supply near school','स्कूल के पास पानी सप्लाई','skool pani supply']){
    assert.equal(rank(query,[temple,school])[0],school);
    assert.equal(rank(query,[temple,school],true)[0],school);
  }
  assert.equal(rank('mandir pani supply',[school,temple])[0],temple);
  assert.deepEqual(rank('school gate',[temple]),[]);
});
test('phone installation, admin, feed, merge, closure and village services', async (t) => {
  const url = new URL(process.env.DATABASE_URL);
  assert.ok(
    ['localhost', '127.0.0.1'].includes(url.hostname) &&
      url.pathname === '/gaon_mobile_test' &&
      (!url.searchParams.has('host') || url.searchParams.get('host').startsWith('/')),
  );
  const password = randomUUID();
  const auth = pilotAuth(password).listen(0, '127.0.0.1');
  await once(auth, 'listening');
  process.env.SUPABASE_URL = 'http://127.0.0.1:' + auth.address().port;
  process.env.SUPABASE_PUBLISHABLE_KEY = 'test';
  const api = server({ dispatch:true }).listen(0, '127.0.0.1');
  await once(api, 'listening');
  const publicApi = server({ citizenOnly: true }).listen(0, '127.0.0.1');
  await once(publicApi, 'listening');
  t.after(async () => {
    publicApi.close();
    api.close();
    auth.close();
    await close();
  });
  const [first, second, boss] = [1, 2, 3].map(() => randomBytes(32).toString('hex'));
  let token;
  async function call(who, action, data = {}, status = 200, endpoint = api) {
    const r = await fetch('http://127.0.0.1:' + endpoint.address().port + '/v1', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Installation': who,
        'x-issue-dispatch': 'v1',
        ...(who === boss && token ? { Authorization: 'Bearer ' + token } : {}),
      },
      body: JSON.stringify({ action, ...data }),
    });
    const body = await r.json();
    assert.equal(r.status, status, action + JSON.stringify(body).slice(0, 120));
    return body;
  }
  token = (await call(boss, 'login', { email: 'admin@demo.example', password })).token;
  for (const action of ['queue','adminHistory','shareOffer','inspectImage','boardAdmin',
    'moderateEntry','assist','original','approve','start','update','reject','resolve',
    'merge','refer','publish','editNotice','withdrawNotice'])
    await call(first,action,{},401);
  for (const action of ['login', 'queue', 'original', 'approve', 'publish'])
    await call(boss, action, {}, 403, publicApi);
  process.env.GAON_ROLL_KEY=randomBytes(32).toString('hex');
  const slip={name:'दीपा शर्मा',ward:1,serial:777,house:23};
  await call(first,'changePassword',{},401);
  await call(boss,'changePassword',{},403,publicApi);
  await call(first,'addSlip',slip,401);
  await call(boss,'addSlip',slip,403,publicApi);
  await call(boss,'addSlip',{...slip,extra:'forbidden'},400);
  await call(boss,'addSlip',slip);
  await call(boss,'addSlip',slip,409);
  const found=await call(first,'electoral',{mode:'suggest',name:'Deepa',house:23});
  assert.equal(found.items.length,1);
  const opened=await call(first,'electoral',{mode:'open',token:found.items[0].token});
  assert.equal(opened.serial,777);
  assert.equal(opened.image,null);
  const {Client:FixtureClient}=await import('pg');
  const fixture=new FixtureClient({connectionString:process.env.DATABASE_URL});
  const transcript={sexText:'F',epicText:'ABC0000123',houseText:'0023',relationText:'राम',relationship:'father'};
  const selection={mode:'open',token:found.items[0].token};
  await fixture.connect();
  try {
    await fixture.query('update mysociety.voter_names set transcript=$1 where token=$2',[{...transcript,age:88,privateNote:'fixture'},selection.token]);
  } finally {await fixture.end();}
  assert.deepEqual((await call(first,'electoral',{...selection})).details,{house:23,...transcript});
  assert.deepEqual((await call(boss,'electoral',selection,200,publicApi)).details,{house:23,...transcript});
  assert.deepEqual((await call(boss,'electoral',selection)).details,{house:23,...transcript});
  const suggestion=await call(first,'electoral',{mode:'suggest',name:'Deepa'});
  assert.deepEqual(Object.keys(suggestion.items[0]).sort(),['label','token','ward']);
  const photo = (await readFile('mobile/server/fixtures/fixture.jpg')).toString('base64');
  const report = {
    key: randomUUID(),
    ward: 1,
    category: 'water',
    description: 'Water pipeline broken near school FictionalSurname 9876543210',
    landmark: 'Private house',
    caller: 'Callback name',
    callback: '9999999999',
    photo,
  };
  const { ticket, ref, issueTopic } = await call(first, 'file', report, 200, publicApi);
  assert.equal((await call(first, 'file', report)).ticket, ticket);
  await call(second, 'file', report, 409);
  assert.deepEqual(await call(first,'receipt',{key:report.key},200,publicApi),{ref});
  assert.deepEqual(await call(second,'receipt',{key:report.key}),{});
  assert.deepEqual(await call(first,'receipt',{key:randomUUID()}),{});
  await call(first,'file',{...report,callback:'0000000000'},409);
  await call(second, 'original', { ticket }, 401);
  await call(first, 'approve', { ticket, version: 1 }, 401);
  assert.equal((await call(second, 'feed')).items.length, 0);
  assert.equal((await call(first, 'feed', { mine: true })).items[0].ticket, ticket);
  const personal = await call(first,'history',{ticket});
  assert.equal(personal.items[0].event,'REPORT_CREATED');
  assert.deepEqual(await call(boss,'adminHistory',{ticket}),personal);
  assert.deepEqual(await call(second,'history',{ticket}),{items:[]});
  await call(second,'adminHistory',{ticket},401);
  await call(boss,'adminHistory',{ticket},403,publicApi);
  assert.ok((await call(boss, 'original', { ticket })).image);
  await call(boss, 'approve', { ticket, version: 1, publicDescription:'Water', showPhoto: true }, 400);
  const activity = async who => (await call(who, 'feed', {mine:true,activity:true})).activity;
  assert.deepEqual(await activity(second), []);
  assert.equal((await activity(first))[0].topic, issueTopic);
  await call(boss,'approve',{ticket,version:1,publicDescription:'  '},400);
  const reviewed = 'Water pipeline broken near school';
  const pendingHome=await call(first,'feed',{home:true,conditional:true});
  assert.equal(pendingHome.items.length,0);
  assert.equal(pendingHome.activity[0].event,'REPORT_CREATED');
  const approved = await call(boss, 'approve', {
    ticket, version: 1, place: 'School gate', publicDescription:reviewed,
  });
  assert.equal((await call(boss,'queue')).items[0].description,report.description);
  assert.equal((await call(second,'feed',{ref})).items[0].description,reviewed);
  assert.deepEqual((await call(second,'feed',{search:'FictionalSurname'})).items,[]);
  assert.deepEqual((await call(second,'match',{ward:1,category:'water',text:'FictionalSurname'})).items,[]);
  assert.equal((await call(first,'feed',{mine:true})).items[0].description,reviewed);
  assert.deepEqual(approved._issueDispatch, {action:'approve', ref, topics:[issueTopic]});
  assert.equal((await activity(first))[0].event,'APPROVE');
  const updatedHome=await call(first,'feed',{home:true,conditional:true,revision:pendingHome.revision});
  assert.equal(updatedHome.activity[0].event,'APPROVE');
  assert.equal(updatedHome.items[0].description,reviewed);
  assert.doesNotMatch(JSON.stringify(updatedHome),/Callback name|9999999999|Private house|FictionalSurname/);
  assert.deepEqual(await activity(second), []);
  assert.doesNotMatch(JSON.stringify(await call(second,'feed',{activity:true})), /gi_[a-f0-9]{64}/);
  await call(second, 'before', { ticket }, 404);
  const publicRow = (await call(second, 'feed', { stage: 'SUBMITTED', ward: 1 })).items[0];
  assert.equal(publicRow.ref, ref);
  const publicHistory = await call(second,'history',{ticket});
  assert.equal(publicHistory.items[0].event,'APPROVE');
  assert.doesNotMatch(JSON.stringify(publicHistory),/Callback name|9999999999|Private house/);
  assert.deepEqual((await call(second,'feed',{exclude:[ticket]})).items,[]);
  assert.equal((await call(boss, 'queue')).items[0].callback, '9999999999');
  assert.doesNotMatch(JSON.stringify(publicRow), /Callback name|9999999999/);
  assert.equal(publicRow.place, 'School gate');
  assert.equal((await call(second, 'feed', { ref: publicRow.ref })).items[0].ticket, ticket);
  assert.equal((await call(second, 'feed', { ward: 2 })).items.length, 0);
  assert.equal((await call(second, 'summary')).total, 1);
  const matches = await call(second, 'match', {
    ward: 1,
    category: 'water',
    text: 'स्कूल के पास पानी की पाइप टूट गई है',
  });
  assert.equal(matches.items[0].ticket, ticket);
  assert.doesNotMatch(JSON.stringify(matches), /98765|Private house/);
  assert.equal((await call(second, 'feed', { search: 'school paani' })).items[0].ticket, ticket);
  assert.equal((await call(second, 'feed', { search: '9876543210' })).items.length, 0);
  await call(first, 'support', { ticket }, 409);
  await Promise.all(Array.from({ length: 5 }, () => call(second, 'support', { ticket })));
  assert.equal((await call(boss, 'queue')).items[0].affected, 2);
  const matchBody = {ward:1,category:'water',text:'school water'};
  const [ownerMatch,supportMatch,otherMatch,noMatch] = await Promise.all([
    call(first,'match',matchBody),call(second,'match',matchBody),
    call(randomBytes(32).toString('hex'),'match',matchBody),
    call(second,'match',{...matchBody,ward:2}),
  ]);
  assert.equal(ownerMatch.items[0].mine,true);
  assert.equal(supportMatch.items[0].mine,false);
  assert.equal(supportMatch.items[0].supported,true);
  assert.equal(otherMatch.items[0].supported,false);
  assert.deepEqual(noMatch.items,[]);
  assert.deepEqual((await call(second,'match',{...matchBody,exclude:[ticket]})).items,[]);
  const secondTopic = (await activity(second))[0].topic;
  assert.notEqual(secondTopic,issueTopic);
  assert.deepEqual(await activity(randomBytes(32).toString('hex')),[]);
  const copy = await call(second, 'file', { ...report, key: randomUUID() });
  assert.equal(copy.issueTopic,secondTopic);
  const merged = await call(boss, 'merge', { ...copy, target: ticket, version: 1 });
  assert.deepEqual(merged._issueDispatch.topics,[issueTopic,copy.issueTopic]);
  assert.equal((await call(first, 'feed')).items[0].affected, 2);
  for(const who of [first,second]){
    const change=(await activity(who)).find(i=>i.ref===ref);
    assert.equal(change.version,3);
    assert.equal(change.event,'MERGE');
    assert.equal((await activity(who)).filter(i=>i.event==='MERGE').length,1);
    assert.deepEqual((await activity(who)).find(i=>i.ref===ref),change);
    assert.equal((await call(who,'history',{ticket})).items.filter(x=>x.event==='MERGE').length,1);
  }
  const mineOpen={mine:true,ward:1,stage:'SUBMITTED'};
  assert.deepEqual((await call(second,'feed',mineOpen)).items.map(x=>x.ref),[ref]);
  assert.equal((await call(second,'feed',{mine:true})).items.find(x=>x.ref===copy.ref).merged,ticket);
  const started = await call(boss, 'start', { ticket, version: 3, note: 'Repair scheduled' });
  assert.deepEqual(started._issueDispatch.topics,[issueTopic,copy.issueTopic]);
  for (const who of [first,second]) assert.equal((await activity(who)).find(i=>i.ref===ref).event,'START');
  const completed = async () => (await call(second, 'village', {kind:'work'})).items;
  assert.deepEqual(await completed(), []);
  await call(boss, 'resolve', { ticket, version: 4, note: 'Fixed', photo }, 400);
  await call(boss, 'resolve', {
    ticket,
    version: 4,
    note: 'Fixed',
    photo,
    publish: true,
  });
  const [repair] = await completed();
  assert.equal(repair.ref, ref);
  assert.equal(repair.title, reviewed);
  assert.equal(repair.detail, 'Fixed');
  assert.equal(repair.kind, 'resolution');
  assert.ok(!JSON.stringify(repair).includes('FictionalSurname'));
  assert.ok(!JSON.stringify(repair).includes(ticket));
  assert.ok((await call(second, 'evidence', { ticket })).image);
  await call(second, 'confirm', { ticket, version: 5 }, 403);
  await call(first, 'reopen', { ticket, version: 5 });
  assert.deepEqual(await completed(), []);
  await call(second, 'evidence', { ticket }, 404);
  await call(boss, 'resolve', { ticket, version: 6, note: 'Repaired again' }, 400);
  await call(boss, 'resolve', { ticket, version: 6, note: 'Repaired again', photo, publish: true });
  assert.deepEqual((await completed()).map(x => x.detail), ['Repaired again']);
  const work = {kind:'work', title:'Park', detail:'New benches', date:'2025-01-01'};
  await call(first, 'publish', work, 401);
  await call(boss, 'publish', {...work, date:'2999-01-01'}, 400);
  await call(boss, 'publish', work);
  const entries = await completed();
  assert.deepEqual(entries.map(x => x.kind), ['resolution','work']);
  const workId = entries[1].id;
  assert.equal(entries[1].date, work.date);
  await call(boss, 'editNotice', {...work,id:workId,title:'Village park'});
  assert.equal((await completed())[1].title,'Village park');
  await call(boss,'withdrawNotice',{kind:'work',id:workId});
  assert.deepEqual((await completed()).map(x => x.ref), [ref]);
  await call(first, 'confirm', { ticket, version: 7 });
  assert.equal((await call(second, 'feed')).items[0].confirmed, true);
  const assisted = await call(boss, 'assist', { ...report, key: randomUUID() });
  await call(boss, 'reject', { ...assisted, version: 1, note: 'Incomplete' });
  assert.equal((await call(first, 'history', assisted)).items.length, 0);
  assert.ok((await call(boss, 'feed', { mine: true })).items.some((x) => x.latest === 'Incomplete'));
  assert.equal((await call(boss,'feed',mineOpen)).items.length,0);
  await call(first, 'village', { kind: 'expense' }, 400);
  await call(boss, 'publish', { kind: 'expense', title: 'Test', detail: 'Test', amount: 500 }, 400);
  for (const kind of ['notice', 'scheme', 'facility', 'office', 'area', 'lost', 'event']) {
    await call(boss, 'publish', {
      kind,
      title: 'Public hall',
      detail: 'Open',
      date: '2026-12-17',
      ward: 1,
    });
    const post = (await call(first, 'village', { kind })).items[0];
    assert.equal(post.title, 'Public hall');
    assert.equal(post.date,kind==='event'?'2026-12-17':null);
    if(kind==='scheme') await call(boss,'withdrawNotice',{id:post.id},404);
    if (kind === 'facility') assert.equal((await call(first, 'facility', { id: post.id })).ward, 1);
  }
  for(const kind of ['contact','area','scheme','office','event']){
    const latest=async()=> (await call(first,'village',{kind})).items[0];
    if(kind==='contact')await call(boss,'publish',{kind,title:'Test office',detail:'12345'});
    const id=(await latest()).id;
    const edit={kind,id,title:'Updated',detail:kind==='contact'?'123456':'New hours',date:'2027-03-01'};
    for(const action of ['editNotice','withdrawNotice'])await call(first,action,edit,401);
    await call(boss,'editNotice',{...edit,kind:'notice'},404);
    if(kind==='contact')await call(boss,'editNotice',{...edit,detail:'invalid'},400);
    if(kind==='event')await call(boss,'editNotice',{...edit,date:'2027-02-29'},400);
    await call(boss,'editNotice',edit);
    assert.equal((await latest()).title,'Updated');
    if(kind==='event') assert.equal((await latest()).date,edit.date);
    await call(boss,'withdrawNotice',edit);
    assert.notEqual((await latest())?.id,id);
  }
  await call(boss,'publish',{kind:'event',date:'2027-02-29',title:'Hall',detail:'Test'},400);
  await call(boss,'publish',{kind:'event',title:'Hall',detail:'Test'});
  assert.equal((await call(first,'village',{kind:'event'})).items[0].date,null);
  await call(boss,'publish',{kind:'notice',title:'Supply',detail:'Monday'});
  const homeSync=(who,revision)=>call(who,'feed',{home:true,conditional:true,revision});
  const snapshot=await homeSync(first);
  assert.deepEqual(snapshot.home.init,await call(first,'init'));
  assert.equal(snapshot.home.notice.detail,'Monday');
  const mine=await call(first,'feed',{mine:true,activity:true});
  for(const key of ['activity','bloodRequests','offerUpdates'])
    assert.deepEqual(snapshot[key],mine[key]);
  assert.deepEqual(snapshot.items,(await call(first,'feed')).items);
  assert.deepEqual(await homeSync(first,snapshot.revision),{unchanged:true,revision:snapshot.revision});
  assert.notEqual((await call(first,'feed',{home:true,conditional:true,popular:true,revision:snapshot.revision})).revision,snapshot.revision);
  const otherHome=await homeSync(second,snapshot.revision);
  assert.notEqual(otherHome.revision,snapshot.revision);
  assert.deepEqual(otherHome.activity,(await call(second,'feed',{mine:true,activity:true})).activity);
  const notices=await call(first,'village',{kind:'notice',conditional:true});
  assert.equal((await call(first,'village',{kind:'notice',conditional:true,revision:notices.revision})).unchanged,true);
  const locations=await call(first,'localities',{conditional:true});
  assert.equal((await call(first,'localities',{conditional:true,revision:locations.revision})).unchanged,true);
  const latestNotice=async()=> (await call(first,'village',{kind:'notice'})).items[0];
  const correction={id:(await latestNotice()).id,title:'Supply',detail:'Tuesday'};
  for(const action of ['editNotice','withdrawNotice']) await call(first,action,correction,401);
  await call(boss,'editNotice',correction);
  assert.equal((await latestNotice()).id,correction.id);
  assert.equal((await latestNotice()).detail,'Tuesday');
  const corrected=await homeSync(first,snapshot.revision);
  assert.equal(corrected.home.notice.detail,'Tuesday');
  assert.equal((await call(first,'village',{kind:'notice',conditional:true,revision:notices.revision})).items[0].detail,'Tuesday');
  assert.equal((await call(second,'summary')).notice.detail,'Tuesday');
  await call(boss,'withdrawNotice',correction);
  assert.equal((await latestNotice()).title,'Public hall');
  assert.equal((await homeSync(first,corrected.revision)).home.notice.title,'Public hall');
  assert.equal((await call(second,'summary')).notice.title,'Public hall');
  const other = await call(first, 'file', { ...report, key: randomUUID(), sharePhoto: true });
  await call(second, 'before', other, 404);
  await call(boss, 'approve', { ...other, version: 1, showPhoto: true, publicDescription:reviewed });
  assert.ok((await call(second, 'before', other, 200, publicApi)).image);
  await call(boss, 'start', { ...other, version: 2, note: 'Started', due: '2020-01-01' });
  assert.equal((await call(first, 'feed', { stage: 'late' })).items[0].ref, other.ref);
  await call(boss, 'resolve', { ...other, version: 3, note: 'Repaired', photo, publish: true });
  assert.equal((await call(first, 'feed', { stage: 'photos' })).items[0].ref, other.ref);
  await call(boss, 'publish', { kind: 'contact', title: 'Contact', detail: 'Not a phone' }, 400);

  for (const kind of ['power', 'water', 'guide']) await call(first, 'village', { kind }, 400);
  for (const action of ['monthly', 'apply', 'review', 'requests', 'certificates'])
    await call(first, action, {}, 404);
  const entry = {
    kind: 'lost',
    person: 'Private person',
    phone: '9999999999',
    title: 'Keys',
    detail: 'Blue ring',
    place: 'Bus stop',
    photo,
    consent: true,
  };
  const item = await call(first, 'submitEntry', entry);
  assert.equal((await call(second, 'board')).items.length, 0);
  await call(second, 'boardImage', item, 404);
  await call(second, 'moderateEntry', { ...item, state: 'active' }, 401);
  await call(second, 'withdrawEntry', { ...item, state: 'closed' }, 404);
  assert.equal((await call(boss, 'boardAdmin')).items[0].phone, entry.phone);
  await call(boss, 'moderateEntry', { ...item, state: 'active' });
  const list = await call(second, 'board');
  assert.equal(list.items[0].title, 'Keys');
  assert.doesNotMatch(JSON.stringify(list), /Private person|9999999999/);
  assert.ok((await call(second, 'boardImage', item)).image);
  await call(first, 'withdrawEntry', { ...item, state: 'closed' });
  await call(second, 'boardImage', item, 404);
  const donor = { ...entry, kind: 'donor', title: 'A+' };
  await call(first, 'submitEntry', { ...donor, consent: false }, 400);
  const volunteer = await call(first, 'submitEntry', donor);
  await call(first, 'submitEntry', donor, 409);
  await call(boss, 'moderateEntry', { ...volunteer, state: 'active' });
  const need = { ...donor, kind: 'need' };
  await call(first, 'submitEntry', need, 400);
  const submission = {...need, publishGroup:true, submissionKey:randomUUID()};
  // A retired storage credential must never block an emergency commit.
  process.env.GAON_WAKE_URL='https://invalid.invalid/expired';
  const replies = await Promise.all(Array.from({length:3},()=>call(first,'submitEntry',submission)));
  delete process.env.GAON_WAKE_URL;
  const request = replies.find(r=>!r.replayed);
  assert.equal(new Set(replies.map(r=>r.id)).size,1);
  const {alertFor,send} = await import('../hosted/gateway/lib/blood.mjs');
  const messages = replies.map(r=>alertFor({...submission,action:'submitEntry'},200,r)).filter(Boolean);
  assert.equal(messages.length,1);
  const dispatched=[];
  for(const message of messages) await send(message,'fake',false,async(url,init)=>{
    const host=new URL(url).hostname;
    if(host==='fcm.googleapis.com') dispatched.push(JSON.parse(init.body).message);
    return Response.json({access_token:'fake',accessToken:'fake',name:'accepted'});
  });
  assert.deepEqual(dispatched.map(m=>m.android.notification.tag),[request.id]);
  await call(first,'submitEntry',{...submission,title:'O+'},409);
  const blood = await call(second, 'board', { section: 'blood' });
  assert.deepEqual(blood.counts, [{ name: 'A+', total: 1 }]);
  assert.equal(blood.items.length, 1);
  assert.equal(blood.items[0].state, 'active');
  assert.doesNotMatch(JSON.stringify(blood), /Private person|9999999999|Bus stop|Blue ring/);
  const live = (await call(second, 'feed')).bloodRequests;
  assert.equal(live.length, 1);
  assert.deepEqual(live[0], { id: request.id, title: 'A+', created: blood.items[0].created, expires:blood.items[0].expires });
  assert.deepEqual((await call(second, 'feed', { mine: true })).bloodRequests, live);
  const {issueAlerts} = await import('../hosted/gateway/lib/activity.mjs');
  const outsider = randomBytes(32).toString('hex');
  const offerData = {id:request.id,phone:'8888888888',consent:true};
  await call(first,'offerBlood',offerData,400);
  await call(second,'offerBlood',{...offerData,consent:false},400);
  const offered = await call(second,'offerBlood',offerData);
  await call(second,'offerBlood',offerData,409);
  const notice = issueAlerts(offered._issueDispatch);
  assert.equal(notice.length,1);
  assert.equal(notice[0].topic,request.issueTopic);
  assert.equal(notice[0].data.route,'blood');
  const viewOffers = async who => (await call(who,who===boss?'boardAdmin':'board',{section:'blood'})).items.find(x=>x.id===request.id).offers;
  const pair = {id:request.id,offer:(await viewOffers(first))[0].id};
  assert.equal((await viewOffers(boss))[0].phone,offerData.phone);
  assert.deepEqual(await viewOffers(outsider),[]);
  const offerNews = async who => (await call(who,'feed',{mine:true,activity:true})).offerUpdates;
  assert.equal((await offerNews(first))[0].event,'OFFER');
  assert.deepEqual(await offerNews(outsider),[]);
  await call(second,'shareOffer',pair,401);
  await call(boss,'shareOffer',pair,409);
  await call(second,'acceptOffer',{...pair,consent:true},403);
  await call(first,'acceptOffer',{...pair,consent:true});
  await call(first,'matchContact',pair,403);
  const shared = await call(boss,'shareOffer',pair);
  assert.deepEqual(shared._issueDispatch.topics,[request.issueTopic,offered.issueTopic]);
  assert.equal((await offerNews(second))[0].event,'SHARED');
  await call(boss,'shareOffer',pair,409);
  assert.doesNotMatch(JSON.stringify([notice,issueAlerts(shared._issueDispatch),await viewOffers(first),await viewOffers(second),await offerNews(first)]),/8888888888|9999999999/);
  assert.equal((await call(first,'matchContact',pair)).phone,offerData.phone);
  assert.equal((await call(second,'matchContact',pair)).phone,submission.phone);
  await call(outsider,'matchContact',pair,404);
  await call(second,'withdrawOffer',pair);
  await call(first,'matchContact',pair,404);
  await call(second, 'withdrawEntry', { ...request, state: 'closed' }, 404);
  await call(first, 'withdrawEntry', { ...request, state: 'closed' });
  assert.deepEqual((await call(second, 'feed')).bloodRequests, []);
  assert.equal((await call(first,'submitEntry',submission)).replayed,true);
  assert.deepEqual((await call(second,'feed')).bloodRequests,[]);
  const nextRequest = await call(first, 'submitEntry', {...submission,submissionKey:randomUUID()});
  assert.notEqual(nextRequest.id,request.id);
  const {Client}=await import('pg');
  const clock=new Client({connectionString:process.env.DATABASE_URL});
  await clock.connect();
  const {privateStore,migrateOne,verifiedBytes}=await import('./images.mjs');
  await assert.rejects(privateStore({getBucket:async id=>({data:{id,public:true}})}));
  const files=new Map();
  const store={
    upload:async(path,bytes)=>{files.set(path,bytes);return {};},
    download:async path=>({data:new Blob([files.get(path)])}),
    remove:async ([path])=>{files.delete(path);return {};},
  };
  await clock.query('begin');
  try {
    assert.equal(await migrateOne(clock,store),true);
    const [path,bytes]=[...files.entries()][0];
    assert.deepEqual(await verifiedBytes(store,path),bytes);
    const {processImage}=await import('../hosted/ops/image-archive.mjs');
    const {imageBytes}=await import('./images.mjs');
    const tx={query:(q,params)=>clock.query(q==='begin'?'savepoint copy':
      q==='rollback'?'rollback to copy':q==='commit'?'release copy':q.replaceAll('gaon_trial_01.','mysociety.'),params)};
    const table='report_photos';
    const row=async()=> (await clock.query('select image,image_key from mysociety.report_photos where image_key=$1',[path])).rows[0];
    let saved;
    const archive={
      save:async(k,b)=>{saved=Buffer.from(b);},
      download:async()=>({data:new Blob([saved])}),
    };
    const run=mode=>processImage(tx,table,path,mode,store,archive);
    await assert.rejects(run('retire'),/integrity/);
    assert.deepEqual((await row()).image,bytes);
    assert.equal(await run('archive'),1);
    assert.equal(await run('retire'),1);
    assert.equal(await run('retire'),0);
    assert.equal((await row()).image,null);
    assert.deepEqual(await imageBytes(await row(),async()=>store),bytes);
    assert.equal((await clock.query('select path from mysociety.image_cleanup where path=$1',[path])).rowCount,0);
    files.set(path,Buffer.from('corrupt'));
    await assert.rejects(verifiedBytes(store,path),/integrity/);
    assert.equal(await run('restore'),1);
    assert.equal(await run('restore'),0);
    assert.deepEqual((await clock.query('select image from mysociety.report_photos where image=$1',[bytes])).rows[0].image,bytes);
    assert.equal(await migrateOne(clock,store),true);
    assert.equal(files.size,0);
    assert.equal(await migrateOne(clock,store),true);
    await clock.query('delete from mysociety.report_photos where image_key=$1',[[...files.keys()][0]]);
    assert.equal(await migrateOne(clock,store),true);
    assert.equal(files.size,0);
  } finally {await clock.query('rollback');}
  const audit = (await clock.query('select * from mysociety.admin_audit')).rows;
  assert.ok(audit.some(a=>a.action==='approve' && a.actor && a.target));
  assert.ok(audit.some(a=>a.action==='boardAdmin' && a.actor));
  assert.equal(audit.filter(a=>a.action==='shareOffer' && a.target===pair.offer && a.actor).length,1);
  assert.equal(audit.filter(a=>a.action==='matchContact' && a.target===pair.offer).length,2);
  assert.doesNotMatch(JSON.stringify(audit),/8888888888|9999999999|Private person/);
  try {
    const migrate = await readFile('supabase/migrations/202612190003_public_description.sql','utf8');
    await clock.query('begin');
    try {
      await clock.query('update mysociety.reports set public_description=null where ticket_code=$1',[other.ticket]);
      await clock.query(migrate);
      const {rows} = await clock.query('select ticket_code,public_description from mysociety.reports where ticket_code in ($1,$2)',[ticket,other.ticket]);
      assert.equal(rows.find(x=>x.ticket_code===ticket).public_description,reviewed);
      assert.match(rows.find(x=>x.ticket_code===other.ticket).public_description,/\[phone\]/);
    } finally { await clock.query('rollback'); }
    const {bloodExpiry}=await import('./community.mjs');
    const {outbox}=await import('./outbox.mjs');
    const work = payload=>outbox(clock,payload);
    assert.equal(await work({op:'claim',id:request.id}), null);
    const job = await work({op:'claim',id:nextRequest.id});
    assert.equal(job.id, nextRequest.id);
    assert.equal(await work({op:'claim',id:nextRequest.id}),null);
    assert.equal((await work({...job,op:'check'})).title, 'A+');
    assert.equal((await work({...job,op:'retry'})).state,'pending');
    await clock.query('update mysociety.alert_outbox set available_at=now() where request_id=$1',[job.id]);
    const fresh = await work({op:'claim',id:job.id});
    assert.notEqual(fresh.lease,job.lease);
    assert.equal(await work({...job,op:'sent'}),null);
    for (const ms of [-1,0,1]) {
      const {rows:[r]}=await clock.query(
        `select ${bloodExpiry} > created_at + interval '24 hours' + $2 * interval '1 millisecond' active
         from mysociety.community_board where id=$1`,[nextRequest.id,ms]);
      assert.equal(r.active,ms<0);
    }
    await call(second,'offerBlood',{...offerData,id:nextRequest.id});
    const expiring = {id:nextRequest.id,offer:(await call(second,'board',{section:'blood'})).items[0].offers[0].id};
    await call(first,'acceptOffer',{...expiring,consent:true});
    await call(boss,'shareOffer',expiring);
    await clock.query("update mysociety.community_board set created_at=now()-interval '24 hours'+interval '2 seconds' where id=$1",[nextRequest.id]);
    const expiringHome=await homeSync(first);
    assert.equal(expiringHome.bloodRequests.length,1);
    await clock.query('select pg_sleep(2.01)');
    assert.deepEqual((await homeSync(first,expiringHome.revision)).bloodRequests,[]);
    assert.deepEqual((await call(second,'feed')).bloodRequests,[]);
    await call(second,'matchContact',expiring,404);
    assert.deepEqual(await offerNews(first),[]);
    assert.equal(await work({...fresh,op:'check'}),null);
    assert.equal((await work({...fresh,op:'expired'})).state,'expired');
    assert.deepEqual((await call(second,'board',{section:'blood'})).items,[]);
    await clock.query("update mysociety.community_board set created_at=now() where id=$1",[nextRequest.id]);
  } finally { await clock.end(); }
  const adminBlood = await call(boss, 'boardAdmin', { section: 'blood' });
  assert.equal(adminBlood.items.find((x) => x.id === nextRequest.id).phone, entry.phone);
  await call(boss, 'moderateEntry', { ...nextRequest, state: 'closed' });
  assert.deepEqual((await call(second, 'feed', { mine: true })).bloodRequests, []);
  await call(first, 'withdrawEntry', { ...volunteer, state: 'closed' });
  assert.deepEqual((await call(second, 'board', { section: 'blood' })).counts, []);
  const routeItem = await call(second, 'file', { ...report, key: randomUUID() });
  await call(boss, 'approve', { ...routeItem, version: 1, publicDescription:reviewed });
  const referral = await call(boss, 'refer', { ...routeItem, version: 2, note: 'Water office' });
  assert.deepEqual(referral._issueDispatch.topics,[routeItem.issueTopic]);
  assert.equal(routeItem.issueTopic,secondTopic);
  const update = await call(boss, 'update', { ...routeItem, version: 3, note: 'Repair visit tomorrow' });
  assert.deepEqual(update._issueDispatch,{ref:routeItem.ref,action:'update',topics:[routeItem.issueTopic]});
  assert.equal((await activity(second)).find(x=>x.ref===routeItem.ref).event,'UPDATE');
  assert.ok(!(await activity(first)).some(x=>x.ref===routeItem.ref));
  assert.equal((await call(first, 'feed', { stage: 'referred' })).items[0].department, 'Water office');
  assert.equal((await call(first, 'feed', { stage: 'shared' })).items[0].ticket, ticket);
  assert.equal((await call(first, 'localities')).items[0].pending, 1);
  await call(boss,'start',{...routeItem,version:4,note:'Work started'});
  const inProgress=(await call(first,'feed',{stage:'referred'})).items[0];
  assert.equal(inProgress.department,'Water office');
  assert.equal(inProgress.status,'IN_PROGRESS');
  await call(boss,'resolve',{...routeItem,version:5,photo,publish:true,note:'Done'});
  assert.equal((await call(first,'feed',{stage:'referred'})).items.length,0);
  assert.equal((await call(first,'feed',{ref:routeItem.ref})).items[0].department,'Water office');
  // Disposable local API only. Two earlier requests used this installation.
  const third = {...submission, submissionKey: randomUUID()};
  const accepted = await call(first, 'submitEntry', third);
  const denied = await call(first, 'submitEntry', {...third, submissionKey: randomUUID()}, 429);
  const mockDispatch = [];
  const candidate = alertFor({...third, action:'submitEntry'}, 429, denied);
  if (candidate) mockDispatch.push(candidate);
  assert.deepEqual(mockDispatch, []);
  assert.equal((await call(first, 'submitEntry', third)).replayed, true);
  assert.deepEqual((await call(second, 'feed')).bloodRequests.map(x=>x.id), [accepted.id]);
  await call(first, 'withdrawEntry', {...accepted, state:'closed'});
  const neighbor = await call(second, 'submitEntry', {...third, submissionKey:randomUUID()});
  await call(second, 'withdrawEntry', {...neighbor, state:'closed'});
  // Run the exact candidate query and capture a small, data-free plan summary.
  const bulk = new Client({connectionString:process.env.DATABASE_URL});
  await bulk.connect();
  try {
    await bulk.query('begin');
    await bulk.query(`insert into mysociety.reports
      (ticket_code,receipt_token_hash,ward_id,category,landmark,description,visibility,created_at)
      select 'MS-'||lpad(i::text,18,'0'),lpad(i::text,64,'0'),1,'water','Hidden',
        case when i=1 then 'Orchid cistern' else 'Ordinary fixture' end,
        'APPROVED',now()-i*interval '1 minute' from generate_series(1,3105) i`);
    await bulk.query('analyze mysociety.reports');
    const {feed} = await import('./issues.mjs');
    // Concentrated support previously produced one full support scan per candidate.
    await bulk.query(`insert into mysociety.report_support(report_id,reporter_key)
      select id,case when i=5000 then 'legacy:skip' else 'app:fixture-'||i end
      from mysociety.reports cross join generate_series(1,5000) i
      where description='Orchid cistern'`);
    await bulk.query('analyze mysociety.report_support');
    const supported = await feed(bulk,{action:'feed',search:'orchid',stage:'shared',popular:true},'app:fixture-1',null);
    assert.equal(supported.items.length,1);
    assert.equal(supported.items[0].affected,5000);
    assert.equal(supported.items[0].supported,true);
    for (const args of [{action:'feed',search:'orchid cistern'},
      {action:'match',text:'orchid cistern',ward:1,category:'water'}]) {
      const measured = {query:async (sql,params)=>{
        const start='declare report_candidates no scroll cursor for ';
        if (sql.startsWith(start)) {
          const plan=(await bulk.query('explain (format json) '+sql.slice(start.length),params)).rows[0]['QUERY PLAN'][0].Plan;
          const scans = node => [node['Node Type'],...(node.Plans ?? []).flatMap(scans)];
          console.log(args.action,'candidate plan', [...new Set(scans(plan))].join(', '));
        }
        return bulk.query(sql,params);
      }};
      const start=performance.now();
      const result=await feed(measured,args,'app:fictional',null);
      console.log(args.action,'3105 fixtures ms',Math.round(performance.now()-start));
      assert.deepEqual(result.items.map(x=>x.description),['Orchid cistern']);
    }
    const page=await feed(bulk,{action:'feed',search:'ordinary',offset:3000},'app:fictional',null);
    assert.equal(page.items.length,30);
    await bulk.query("update mysociety.reports set visibility='PENDING_REVIEW' where description='Orchid cistern'");
    assert.deepEqual((await feed(bulk,{action:'feed',search:'orchid'},'app:fictional',null)).items,[]);
  } finally {
    await bulk.query('rollback');
    await bulk.end();
  }
  await call(boss, 'logout');
  await call(boss, 'queue', {}, 401);
});

test('concurrent public matches share one scan, recheck visibility and release failed scans', async()=>{
  const {createMatcher} = await import('./issues.mjs');
  let scans=0,released=0,reads=0;
  const match = createMatcher({
    async connect(){
      scans++;
      return {
        async query(sql){
          if (sql.startsWith('fetch')) {
            if (scans===1) throw Error('interrupted');
            return {rows:[{ticket:'sample',description:'water pipe',affected:1}]};
          }
        },
        release(){released++},
      };
    },
    async query(sql,params){
      reads++;
      assert.deepEqual(params.at(-1),['sample']);
      assert.ok(sql.includes("r.visibility='APPROVED'"));
      return {rows:[]}; // withdrawn after ranking
    },
  });
  const body={action:'match',text:'water pipe',ward:1,category:'water'};
  const pair=()=>Promise.allSettled([match(body,'one'),match(body,'two')]);
  assert.deepEqual((await pair()).map(x=>x.status),['rejected','rejected']);
  assert.deepEqual((await pair()).map(x=>x.value),[{items:[]},{items:[]}]);
  assert.deepEqual([scans,released,reads],[2,2,2]);
});

test('distinct descriptions share a scan but keep separate results across cursor pages',async()=>{
  const {createMatcher}=await import('./issues.mjs');
  let scans=0;
  const rows=['water pipe','school tap'].map((description,i)=>({description,ticket:'T'+i,affected:1}));
  const match=createMatcher({
    async connect(){
      scans++;
      let first=true;
      return {
        async query(sql){
          if (!sql.startsWith('fetch')) return;
          if (!first) return {rows:[rows[1]]};
          first=false;
          return {rows:[rows[0],...Array.from({length:255},()=>({description:'stone',affected:1}))]};
        },
        release(){},
      };
    },
    async query(sql,params){
      return {rows:rows.filter(row=>params.at(-1).includes(row.ticket))};
    },
  });
  const run=text=>match({action:'match',ward:1,category:'water',text},'local');
  const replies=await Promise.all([run('pipe water'),run('school tap'),run('mosquito')]);
  assert.deepEqual(replies.map(r=>r.items.map(x=>x.ticket)),[['T0'],['T1'],[]]);
  assert.equal(scans,1);
});

test('pending match cap covers partially filled batches and still admits duplicates',async()=>{
  const {createMatcher}=await import('./issues.mjs');
  const match=createMatcher({
    async connect(){
      return {async query(){return {rows:[]};},release(){}};
    },
  });
  const run=(ward,i)=>match({action:'match',text:'water pipe '+i,ward,category:'water'},'fixture');
  const pending=Array.from({length:1023},(_,i)=>run(1,i));
  pending.push(run(2,0),run(2,0));
  await assert.rejects(run(2,1),/retry shortly/);
  await Promise.all(pending);
  assert.deepEqual(await run(2,1),{items:[]});
});
