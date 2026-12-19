import {z} from 'zod';
import {createHmac} from 'node:crypto';
import {check, limit} from './auth.mjs';
import {spelling} from './match.mjs';

export function voterName(input) {
  return spelling(input.normalize('NFC').toLowerCase().replace(/[^a-z\u0900-\u097f]/gu,''))
    .replaceAll('singh','sinh').replaceAll('sh','s').replaceAll('ou','au')
    .replace(/(.)\1+/g,'$1');
}

export function lookupKey(ward, name, kind, number) {
  check(process.env.GAON_ROLL_KEY?.length>=32,'Lookup unavailable',503);
  return createHmac('sha256',process.env.GAON_ROLL_KEY)
    .update(['dhindha-2026-10',ward,voterName(name),kind,number].join(':')).digest('hex');
}

export async function electoral(db,b,key,network) {
  const q=z.object({
    ward:z.number().int().min(1).max(9),
    name:z.string().trim().min(2).max(100).regex(/^[a-zA-Z\u0900-\u0963\u200c\u200d .'-]+$/u),
    kind:z.enum(['house','serial']),number:z.number().int().min(0).max(999999),
  }).parse(b);
  check(voterName(q.name).length>0 && network);
  await limit(db,'roll:'+key,10,60);
  await limit(db,'roll-network:'+network,90,60);
  const {rows}=await db.query(
    'select serial, image from mysociety.electoral_slips where lookup=$1 and ward=$2 limit 2',
    [lookupKey(q.ward,q.name,q.kind,q.number),q.ward]);
  if(rows.length!==1) return {matched:false,ambiguous:rows.length>1};
  return {matched:true,serial:rows[0].serial,image:rows[0].image};
}
