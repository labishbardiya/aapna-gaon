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
  if(b.mode==="suggest" || b.mode==="open") return suggest(db,b,key,network);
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

// Symmetric deletion keys allow a single typo without scanning the roll.
export function variants(word) {
  const keys=[word];
  if(word.length>=4) for(let n=0;n<word.length;n++)
    keys.push(word.slice(0,n)+word.slice(n+1));
  return keys;
}

export function nameIndex(names) {
  const keys=new Set();
  for(const name of names) {
    for(const term of [name,...name.split(/\s+/)]) {
      const word=voterName(term);
      for(let n=2;n<=word.length;n++) keys.add(word.slice(0,n));
    }
  }
  return {keys:[...keys],variants:[...new Set([...keys].filter(k=>k.length>=4).flatMap(variants))]};
}

export async function suggest(db,b,key,network) {
  check(network && process.env.GAON_ROLL_KEY?.length>=32,'Lookup unavailable',503);
  await limit(db,'names:'+key,45,60);
  await limit(db,'names-net:'+network,450,60);
  if(b.mode==='open'){
    const token=z.string().regex(/^[0-9a-f]{64}$/).parse(b.token);
    const {rows}=await db.query(
      `select n.ward,n.serial,s.image,(n.details - 'age') ||
         jsonb_strip_nulls(jsonb_build_object(
           'sexText',n.transcript->'sexText','houseText',n.transcript->'houseText',
           'epicText',n.transcript->'epicText','relationText',n.transcript->'relationText',
           'relationship',n.transcript->'relationship')) as details from mysociety.voter_names n
       left join mysociety.electoral_slips s on s.lookup=n.token
       where n.token=$1 limit 1`,[token]);
    return rows.length ? {matched:true,...rows[0]} : {matched:false};
  }
  const q=z.object({name:z.string().trim().min(2).max(80),
    ward:z.number().int().min(1).max(9).optional(),
    house:z.number().int().min(0).max(999999).optional(),
    serial:z.number().int().min(1).max(999999).optional()}).parse(b);
  const word=voterName(q.name);
  if(word.length<2)return {items:[]};
  const {rows}=await db.query(
    `select token,ward,label from mysociety.voter_names
     where (keys @> array[$1::text] or variants && $2::text[])
       and ($3::int is null or ward=$3) and ($4::int is null or serial=$4)
       and ($5::text is null or house_key=$5)
     order by (keys @> array[$1::text]) desc, length(label),ward,serial limit 8`,
    [word,word.length>=4?variants(word):[],q.ward??null,q.serial??null,
      q.house==null?null:lookupKey(0,'','house',q.house)]);
  return {items:rows};
}

// Staff additions have no scanned source image. Never overwrite a roll entry.
export async function addSlip(db,b,user) {
  check(user,'Admin required',403);
  const {name,ward,serial,house}=z.object({
    action:z.literal('addSlip'),
    name:z.string().trim().min(2).max(80).regex(/^[a-zA-Z\u0900-\u0963\u200c\u200d .'-]+$/u),
    ward:z.number().int().min(1).max(9),
    serial:z.number().int().min(1).max(999999),
    house:z.number().int().min(0).max(999999).optional(),
  }).strict().parse(b);
  const {keys,variants}=nameIndex([name]);
  check(keys.length>0);
  const inserted=await db.query(
    `insert into mysociety.voter_names(token,ward,label,keys,variants,house_key,serial,details)
     values ($1,$2,$3,$4,$5,$6,$7,jsonb_build_object('house',$8::int)) on conflict do nothing`,
    [lookupKey(ward,name,'serial',serial),ward,name,keys,variants,
     house==null?null:lookupKey(0,'','house',house),serial,house??null]);
  check(inserted.rowCount===1,'Ward and serial already exist',409);
  return {added:true};
}
