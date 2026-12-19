import { getVercelOidcToken } from '@vercel/oidc';
import { send } from '../lib/blood.mjs';
import { allowDelivery, upstreamOrigin } from '../lib/environment.mjs';
import { recover, remote } from '../lib/outbox.mjs';
export default async function handler(req,res) {
  res.setHeader('Cache-Control','private,no-store');
  if (req.method !== 'GET' || !process.env.CRON_SECRET ||
      req.headers.authorization !== 'Bearer '+process.env.CRON_SECRET) return res.status(403).end();
  try {
    const staged = process.env.GAON_TARGET === 'staging' && upstreamOrigin() === 'https://aapna-gaon-api-staging.vercel.app';
    if (!staged && !allowDelivery()) return res.status(403).end();
    // Staging can consume only its isolated synthetic queue, without obtaining a sender identity.
    const health = await recover(remote, staged ? async ()=>'mock' : getVercelOidcToken,
      staged ? async ()=>{} : send, req.headers['x-gaon-monitor']==='v1');
    if (health) return res.status(200).json(health);
    return res.status(204).end();
  } catch {
    console.error('Blood alert worker unavailable');
    return res.status(503).end();
  }
}
