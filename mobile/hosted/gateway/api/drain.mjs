import { getVercelOidcToken } from '@vercel/oidc';
import { send } from '../lib/blood.mjs';
import { deliver, remote } from '../lib/outbox.mjs';
export default async function handler(req,res) {
  res.setHeader('Cache-Control','private,no-store');
  if (req.method !== 'GET' || !process.env.CRON_SECRET ||
      req.headers.authorization !== 'Bearer '+process.env.CRON_SECRET) return res.status(403).end();
  try {
    await Promise.all(Array.from({length:4},()=>deliver(remote,getVercelOidcToken,send)));
    return res.status(204).end();
  } catch {
    console.error('Blood alert worker unavailable');
    return res.status(503).end();
  }
}
