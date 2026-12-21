import {wake} from '../wake.mjs';
import {waitUntil} from '@vercel/functions';
import {syncImages} from '../mobile/server/images.mjs';
import {binding} from '../isolation.mjs';
import { server } from '../mobile/server/main.mjs';
import { Readable } from 'node:stream';
import { createHmac } from 'node:crypto';
process.env.RECEIPT_SECRET = createHmac('sha256', process.env.RECEIPT_SECRET)
  .update('gaon_trial_01')
  .digest('hex');
import * as sessions from '../pilot-session.mjs';
const pilot = server({ sessions, dispatch: true, gateway: true,
  beforeEmergencyCommit: wake().arm,
  afterPhotoCommit: pool=>{
    if (process.env.GAON_COPY_IMAGES==='yes')
      waitUntil(syncImages(pool).catch(()=>console.error('Photo sync deferred')));
  } });
export default function handler(req, res) {
  if (binding(process.env) && req.headers['x-gaon-access'] !== process.env.GAON_GATEWAY_SECRET)
    return res.status(403).end();
  if (req.method !== 'POST') return res.status(405).end();
  const raw = req.body;
  const input = Buffer.isBuffer(raw)
    ? raw
    : Buffer.from(typeof raw === 'string' ? raw : JSON.stringify(raw ?? {}));
  const stream = Object.assign(Readable.from([input]), {
    method: 'POST',
    url: '/v1',
    headers: req.headers,
  });
  return pilot.listeners('request')[0](stream, res);
}
