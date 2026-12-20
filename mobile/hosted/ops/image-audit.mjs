// Compare authorized object downloads to the retained rollback copy. No writes.
import {createInterface} from 'node:readline';

export async function inventory(lines) {
  const keys = new Set();
  for await (const key of lines) {
    if (!/^[0-9a-f-]{36}\/[0-9a-f]{64}\.jpg$/.test(key) || keys.has(key))
      throw Error('Invalid or repeated inventory entry');
    keys.add(key);
  }
  return keys;
}

export async function audit(db, read, keys) {
  const totals = {verified:0, pending:0, failed:0, cleanup:0};
  await db.query('begin isolation level repeatable read read only');
  try {
    const result = await db.query('select count(*) as total from gaon_trial_01.image_cleanup');
    totals.cleanup = Number(result.rows[0].total);
    if (keys) {
      totals.missing = 0;
      const cleanup = await db.query('select path from gaon_trial_01.image_cleanup');
      for (const row of cleanup.rows) keys.delete(row.path);
    }
    for (const table of ['report_photos','resolution_evidence','community_board']) {
      await db.query(`declare photos cursor for
        select image_key, coalesce(sha256(image), decode(substring(image_key from '/([0-9a-f]{64})[.]jpg$'),'hex')) digest from gaon_trial_01.${table}
        where image_key is not null or image is not null`);
      while (true) {
        const {rows} = await db.query('fetch forward 50 from photos');
        if (!rows.length) break;
        for (const {image_key:key, digest} of rows) {
          if (!key) {
            totals.pending++;
            continue;
          }
          if (keys && !keys.delete(key)) totals.missing++;
          try {
            if (!digest || !digest.equals(await read(key))) totals.failed++;
            else totals.verified++;
          } catch {
            totals.failed++;
          }
        }
      }
      await db.query('close photos');
    }
    if (keys) totals.unreferenced = keys.size;
    return totals;
  } finally {
    await db.query('rollback');
  }
}

if (import.meta.main) {
  const {DATABASE_URL, GAON_AUDIT_IMAGES} = process.env;
  if (!DATABASE_URL || GAON_AUDIT_IMAGES !== 'yes') throw Error('Configure isolated audit and opt in');
  const {default:pg} = await import('pg');
  const {createHash} = await import('node:crypto');
  const {privateStore,verifiedBytes} = await import('../../server/images.mjs');
  const {verifyDatabase} = await import('../backend/isolation.mjs');
  const db = new pg.Client({connectionString:DATABASE_URL,connectionTimeoutMillis:10000});
  try {
    const args = process.argv.slice(2);
    if (args.length && (args.length !== 1 || args[0] !== '--inventory'))
      throw Error('Invalid audit arguments');
    const keys = args.length ? await inventory(createInterface({input:process.stdin})) : undefined;
    await db.connect();
    await verifyDatabase(db);
    const store = await privateStore();
    const totals = await audit(db, async key =>
      createHash('sha256').update(await verifiedBytes(store,key)).digest(), keys);
    console.log(JSON.stringify(totals));
    if (totals.failed || totals.pending || totals.cleanup || totals.missing || totals.unreferenced) process.exitCode = 1;
  } catch {
    console.error('Unable to verify private image copies');
    process.exitCode = 2;
  } finally {
    await db.end();
  }
}
