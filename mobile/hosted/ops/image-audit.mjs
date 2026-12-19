// Compare authorized object downloads to the retained rollback copy. No writes.
export async function audit(db, read) {
  const totals = {verified:0, pending:0, failed:0, cleanup:0};
  await db.query('begin isolation level repeatable read read only');
  try {
    const result = await db.query('select count(*) as total from gaon_trial_01.image_cleanup');
    totals.cleanup = Number(result.rows[0].total);
    for (const table of ['report_photos','resolution_evidence','community_board']) {
      await db.query(`declare photos cursor for
        select image_key, sha256(image) digest from gaon_trial_01.${table}
        where image_key is not null or image is not null`);
      while (true) {
        const {rows} = await db.query('fetch forward 50 from photos');
        if (!rows.length) break;
        for (const {image_key:key, digest} of rows) {
          if (!key) {
            totals.pending++;
            continue;
          }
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
  const db = new pg.Client({connectionString:DATABASE_URL,connectionTimeoutMillis:10000});
  try {
    const store = await privateStore();
    await db.connect();
    const totals = await audit(db, async key =>
      createHash('sha256').update(await verifiedBytes(store,key)).digest());
    console.log(JSON.stringify(totals));
    if (totals.failed || totals.pending || totals.cleanup) process.exitCode = 1;
  } catch {
    console.error('Unable to verify private image copies');
    process.exitCode = 2;
  } finally {
    await db.end();
  }
}
