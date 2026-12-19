import { allowDelivery } from './environment.mjs';
const project = 'aapno-gaon-push-152467ab';
const audience = '//iam.googleapis.com/projects/601102324416/locations/global/workloadIdentityPools/gaon-vercel/providers/pilot';

export function alertFor(input, status, result) {
  if (status !== 200 || result?.replayed || input?.action !== 'submitEntry' || input.kind !== 'need' ||
      input.consent !== true || input.publishGroup !== true ||
      !/^(AB|A|B|O)[+-]$/.test(input.title) || !/^[a-f0-9-]{36}$/.test(result?.id)) return;
  return {
    topic: 'gaon_blood_v1',
    notification: {
      title: input.title + ' खून की ज़रूरत है · Blood needed',
      body: 'मदद के लिए गाँव ऐप खोलें · Open the village app to help.',
    },
    data: { route: 'blood' },
    android: { priority: 'HIGH', ttl: '900s', notification: {
      channel_id: 'blood_requests', tag: result.id, sound: 'default',
    } },
    apns: { headers: { 'apns-priority': '10', 'apns-push-type': 'alert',
      'apns-expiration': String(Math.floor(Date.now()/1000)+900), 'apns-collapse-id': result.id },
      payload: { aps: { sound: 'default' } } },
  };
}

export async function send(message, jwt, validateOnly = false, request = fetch) {
  if (request === fetch && !allowDelivery()) throw Error('Live delivery disabled');
  async function post(url, body, token) {
    for (let n=0; n<2; n++) {
      const response = await request(url, {
        method: 'POST', redirect: 'error', signal: AbortSignal.timeout(3500),
        headers: { 'content-type': 'application/json', ...(token ? {authorization:'Bearer '+token} : {}) },
        body: JSON.stringify(body),
      });
      if (response.ok) return response.json();
      if (response.status !== 503 || n || response.headers.get('retry-after'))
        throw Error((token ? 'FCM ' : 'STS ') + response.status);
      await new Promise(resolve=>setTimeout(resolve,1100));
    }
  }
  const {access_token} = await post('https://sts.googleapis.com/v1/token', {
    audience, grantType:'urn:ietf:params:oauth:grant-type:token-exchange',
    requestedTokenType:'urn:ietf:params:oauth:token-type:access_token',
    scope:'https://www.googleapis.com/auth/cloud-platform',
    subjectTokenType:'urn:ietf:params:oauth:token-type:jwt',subjectToken:jwt,
  });
  if(!access_token) throw Error('Missing STS token');
  const {accessToken} = await post(
    'https://iamcredentials.googleapis.com/v1/projects/-/serviceAccounts/gaon-alerts@'+project+'.iam.gserviceaccount.com:generateAccessToken',
    {scope:['https://www.googleapis.com/auth/firebase.messaging'],lifetime:'300s'},access_token);
  if(!accessToken) throw Error('Missing sender token');
  return post('https://fcm.googleapis.com/v1/projects/'+project+'/messages:send',
    {message,validateOnly},accessToken);
}
