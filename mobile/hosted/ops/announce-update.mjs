import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {checkDownload} from './delivery.mjs';
import {requirePublished} from './release-checks.mjs';

const base = 'https://aapno-gaon-mobile-pilot.vercel.app/';
const repo = 'https://api.github.com/repos/labishbardiya/aapna-gaon';
const fcm = 'https://fcm.googleapis.com/v1/projects/aapno-gaon-push-152467ab/messages:send';

export async function announce(env, expected, request = fetch) {
  const send = env.SEND_NOTICE === 'true';
  const version = send ? env.UPDATE_VERSION : expected.version;
  assert.equal(env.GITHUB_REF, 'refs/heads/main');
  assert.equal(env.GITHUB_EVENT_NAME, 'workflow_dispatch');
  assert.match(version, /^\d+\.\d+\.\d+$/);
  assert.equal(version, expected.version);
  assert.ok(env.GH_TOKEN && (!send || env.FCM_ACCESS_TOKEN), 'Missing workflow credentials');
  const github = {authorization: 'Bearer '+env.GH_TOKEN};
  async function json(url,headers={},body) {
    const result = await request(url,{headers:{...headers,'Content-Type':'application/json'},
      method:body?'POST':'GET',body:JSON.stringify(body),redirect:'error',signal:AbortSignal.timeout(20000)});
    assert.ok(result.ok, 'Request failed for '+url+' HTTP '+result.status);
    return result.json();
  }
  const release = await json(repo+'/releases/latest',github);
  const live = await json(base+'preview.json');
  requirePublished(live,release,expected);
  await checkDownload(base,live,request);
  if (!send) return 'Verified v'+version+'. No notification sent.';
  const message = {
    // Existing releases subscribe to this one village-wide topic.
    topic:'gaon_blood_v1',
    notification:{
      title:'Aapna Gaon · अपडेट उपलब्ध है · v'+version,
      body:'ऐप खोलकर अपडेट करें। पहले ही अपडेट कर लिया है तो कुछ न करें। Open the app to update if you haven’t already.',
    },
    android:{priority:'NORMAL',ttl:'86400s',collapse_key:'gaon_update',
      notification:{channel_id:'issue_updates',tag:'gaon_update',sound:'default'}},
  };
  const notify = validateOnly => json(fcm,{authorization:'Bearer '+env.FCM_ACCESS_TOKEN},{message,validateOnly});
  await notify(true);
  // Atomic, fail-closed claim. Never retry an ambiguous FCM result.
  const ref = 'refs/tags/announced/v'+version;
  await json(repo+'/git/refs',github,{ref,sha:env.GITHUB_SHA});
  const receipt = await notify(false);
  assert.ok(receipt.name,'FCM acceptance unknown. Check the run before retrying.');
  return 'FCM accepted v'+version+' '+receipt.name;
}

if (import.meta.main) {
  const expected = JSON.parse(readFileSync(new URL('../gateway/public/preview.json',import.meta.url)));
  console.log(await announce(process.env,expected));
}
