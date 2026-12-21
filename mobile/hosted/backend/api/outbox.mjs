import {wake} from '../wake.mjs';
import {waitUntil} from '@vercel/functions';
import {syncImages} from '../mobile/server/images.mjs';
import {verifyDatabase} from '../isolation.mjs';
import { Pool } from 'pg';
import { outbox } from '../mobile/server/outbox.mjs';
const db = new Pool({
  onConnect: verifyDatabase,connectionString:process.env.DATABASE_URL,max:2,connectionTimeoutMillis:3000,statement_timeout:5000});
export default async function handler(req,res) {
  res.setHeader('Cache-Control','private,no-store');
  const secret = process.env.OUTBOX_SECRET;
  if (req.method !== 'POST' || !secret || req.headers.authorization !== 'Bearer '+secret)
    return res.status(403).end();
  try {
    const marker=wake();
    if (req.body.op==='health' && await marker.idle())
      return res.status(200).json({result:{outstanding:0,failures:0,overdue:0,idle:true}});
    const result = await outbox(db,req.body);
    if (req.body.op === 'health' && process.env.GAON_COPY_IMAGES === 'yes') {
      waitUntil(syncImages(db).catch(() => console.error('Private image sync failed')));
    }
    if (req.body.op==='health' && (result.outstanding || result.failures))
      await marker.arm().catch(()=>console.error('Recovery marker renewal failed'));
    return res.status(200).json({result});
  } catch {
    console.error('Outbox operation unavailable');
    return res.status(503).end();
  }
}
