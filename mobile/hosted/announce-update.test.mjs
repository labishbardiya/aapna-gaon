import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {announce} from './ops/announce-update.mjs';
import {assetURL} from './ops/delivery.mjs';

const expected = {version:'1.2.3',versionCode:42,sha256:createHash('sha256').update('fixture').digest('hex')};
const env = {GITHUB_REF:'refs/heads/main',GITHUB_EVENT_NAME:'workflow_dispatch',GITHUB_SHA:'a'.repeat(40),
  UPDATE_VERSION:expected.version,GH_TOKEN:'fixture',FCM_ACCESS_TOKEN:'fixture',SEND_NOTICE:'true'};
function fixture({live=expected,bytes='fixture',timeout=false,claimed=false,refError=false}={}) {
  const events=[];

  function request(url,options) {
    if (options.redirect==='manual') return Response.redirect(assetURL(expected.version),307);
    if (options.redirect==='follow') return new Response(bytes);
    if (url.endsWith('/preview.json')) return Response.json(live);
    if (url.endsWith('/releases/latest')) return Response.json({tag_name:'v1.2.3',draft:false,
      assets:[{name:'Aapna-Gaon-1.2.3.apk',digest:'sha256:'+expected.sha256,state:'uploaded'}]});
    if (url.endsWith('/git/ref/tags/announced/v1.2.3')) {
      return claimed ? Response.json({ref:'refs/tags/announced/v1.2.3'}) : new Response(null,{status:404});
    }
    const body=JSON.parse(options.body);
    if (url.endsWith('/git/refs')) {
      assert.equal(body.ref,'refs/tags/announced/v1.2.3');
      if (claimed || refError) return new Response(null,{status:422});
      claimed=true;
      events.push('claim');
      return Response.json({},{status:201});
    }
    assert.ok(url.endsWith('/messages:send'));
    assert.equal(body.message.topic,'gaon_blood_v1');
    assert.equal(body.message.android.notification.channel_id,'issue_updates');
    assert.equal(body.message.data,undefined);
    assert.match(body.message.notification.title,/1\.2\.3/);
    events.push(body.validateOnly?'validate':'send');
    if (!body.validateOnly && timeout) throw Error('unknown delivery');
    return Response.json({name:'test-id'});
  }
  return {events,request};
}

test('default dry run validates without claiming a release',async()=>{
  const f=fixture();
  await announce({...env,SEND_NOTICE:undefined,UPDATE_VERSION:undefined,FCM_ACCESS_TOKEN:undefined},expected,f.request);
  assert.deepEqual(f.events,[]);
});

test('invalid branch, event, version, stale manifest or corrupt APK block sends',async()=>{
  for (const override of [{GITHUB_REF:'refs/heads/dev'},{GITHUB_EVENT_NAME:'push'},{UPDATE_VERSION:'1.2.2'}]) {
    await assert.rejects(announce({...env,...override},expected,fixture().request));
  }
  for (const f of [fixture({live:{...expected,versionCode:41}}),fixture({bytes:'wrong'})]) {
    await assert.rejects(announce(env,expected,f.request));
    assert.deepEqual(f.events,[]);
  }
});

test('two operators can only claim one send, including on uncertain delivery',async()=>{
  for (const timeout of [false,true]) {
    const f=fixture({timeout});
    const results=await Promise.allSettled([1,2].map(()=>announce(env,expected,f.request)));
    assert.equal(f.events.filter(e=>e==='validate').length,2);
    assert.equal(results.filter(r=>r.status==='fulfilled').length,timeout?1:2);
    assert.deepEqual(f.events.filter(e=>e!=='validate'),['claim','send']);
  }
});

test('existing attempt skips approval and Firebase without claiming delivery', async()=>{
  const f=fixture({claimed:true});
  for (const flag of ['false','true']) {
    const result=await announce({...env,SEND_NOTICE:flag},expected,f.request);
    assert.match(result,/Already announced or attempted/);
  }
  assert.deepEqual(f.events,[]);
});

test('unexpected 422 still fails when no matching claim exists',async()=>{
  const f=fixture({refError:true});
  await assert.rejects(announce(env,expected,f.request),/HTTP 422/);
  assert.deepEqual(f.events,['validate']);
});
