import assert from 'node:assert/strict';
import {test} from 'node:test';
import {randomUUID} from 'node:crypto';
import {alertFor,send} from './gateway/lib/blood.mjs';

const input={action:'submitEntry',kind:'need',title:'AB-',phone:'9999999999',place:'Private',detail:'Sensitive',person:'Name',publishGroup:true,consent:true};
const result={id:randomUUID()};
test('only a committed, consented request can generate a public alert',()=>{
  for(const diff of [{action:'feed'},{kind:'donor'},{kind:'lost'},{title:'Private'},{consent:false},{publishGroup:false}])
    assert.equal(alertFor({...input,...diff},200,result),undefined);
  assert.equal(alertFor(input,400,result),undefined);
  assert.equal(alertFor(input,200,{}),undefined);
  const msg=alertFor(input,200,result);
  assert.equal(msg.android.notification.tag,result.id);
  assert.match(msg.notification.title,/AB-/);
  assert.doesNotMatch(JSON.stringify(msg),/9999999999|Private|Sensitive|Name/);
  assert.deepEqual(msg.data,{route:'blood'});
});
test('short-lived identity exchange and FCM dispatch',async()=>{
  const seen=[];
  const message=alertFor(input,200,result);
  const reply=await send(message,'jwt',false,async(url,opts)=>{
    seen.push([new URL(url).hostname,opts.headers.authorization,JSON.parse(opts.body)]);
    return Response.json([{access_token:'sts'},{accessToken:'sender'},{name:'accepted'}][seen.length-1]);
  });
  assert.equal(reply.name,'accepted');
  assert.equal(seen[0][2].subjectToken,'jwt');
  assert.equal(seen[1][1],'Bearer sts');
  assert.deepEqual(seen[2],['fcm.googleapis.com','Bearer sender',{message,validateOnly:false}]);
  await assert.rejects(send(message,'jwt',false,async()=>new Response(null,{status:403})),/STS 403/);
});
