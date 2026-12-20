import { upstreamOrigin, stageAccess } from '../lib/environment.mjs';
import { deliver, remote } from '../lib/outbox.mjs';
import { networkTag } from '../lib/network.mjs';
import { issueAlerts } from '../lib/activity.mjs';
import { waitUntil } from '@vercel/functions';
import { getVercelOidcToken } from '@vercel/oidc';
import { alertFor, send } from '../lib/blood.mjs';
export default async function handler(req, res) {
  res.setHeader('Cache-Control', 'private,no-store');
  res.setHeader('X-Content-Type-Options', 'nosniff');
  if (!stageAccess(req.headers)) return res.status(403).json({error:'Unavailable'});
  if (req.method !== 'POST' || !req.headers['content-type']?.startsWith('application/json'))
    return res.status(400).json({ error: 'Expected JSON' });
  const installation = req.headers['x-installation'];
  if (!/^[0-9a-f]{64}$/.test(installation))
    return res.status(400).json({ error: 'Invalid installation' });
  const body = JSON.stringify(req.body);
  if (!body || Buffer.byteLength(body) >= 550000)
    return res.status(413).json({ error: 'Check upload size' });
  const network = networkTag(req.headers['x-vercel-forwarded-for'], process.env.PILOT_UPSTREAM);
  const upstream = await fetch(upstreamOrigin() + '/api/v1', {
    method: 'POST',
    redirect: 'error',
    signal: AbortSignal.timeout(23000),
    headers: {
      'content-type': 'application/json',
      'x-installation': installation,
      ...(network ? { 'x-gaon-network': network } : {}),
      ...(process.env.GAON_GATEWAY_SECRET ? {'x-gaon-access':process.env.GAON_GATEWAY_SECRET} : {}),
      'x-issue-dispatch': 'v1',
      'x-gaon-outbox': 'v1',
      ...(req.headers.authorization ? { authorization: req.headers.authorization } : {}),
      'x-vercel-protection-bypass': process.env.PILOT_UPSTREAM,
    },
    body,
  });
  if (!upstream.headers.get('content-type')?.startsWith('application/json'))
    return res.status(503).json({ error: 'Service unavailable' });
  const result = await upstream.json();
  const event = result._issueDispatch;
  delete result._issueDispatch;
  if (process.env.GAON_TARGET === 'staging') return res.status(upstream.status).json(result);
  if (upstream.ok && event && event.action === req.body.action) {
    waitUntil((async () => {
      try {
        const jwt = await getVercelOidcToken();
        const messages = issueAlerts(event);
        for (let i = 0; i < messages.length; i += 4) {
          const results = await Promise.allSettled(messages.slice(i, i+4).map(msg => send(msg, jwt)));
          if (results.some(r => r.status === 'rejected')) console.error('Issue push failed');
        }
      } catch { console.error('Issue push identity unavailable'); }
    })());
  }
  const alert = alertFor(req.body, upstream.status, result);
  if (alert) {
    waitUntil(deliver(remote,getVercelOidcToken,send,result.id)
      .catch(()=>console.error('Blood alert deferred to worker')));
  }
  return res.status(upstream.status).json(result);
}
