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
    const result = await outbox(db,req.body);
    if (req.body.op === 'health' && process.env.GAON_COPY_IMAGES === 'yes' && new Date().getUTCMinutes()%30===0) {
      waitUntil(syncImages(db).catch(() => console.error('Private image sync failed')));
    }
    return res.status(200).json({result});
  } catch {
    console.error('Outbox operation unavailable');
    return res.status(503).end();
  }
}
