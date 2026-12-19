const legacy='prj_WRAqmBUDFcG6lsTm6LrtqZAdaRMx';
const dedicated=new Map([
  ['prj_bDONLcvQaBIyRGYzawMGJCgRnia8','production'],
  ['prj_yzbFEJ8BkA6D2NBimt7cBp9V08A6','staging'],
]);

export function binding(env){
  if (!env.VERCEL && !env.GAON_VILLAGE && !env.VERCEL_PROJECT_ID) return null;
  if (env.VERCEL_PROJECT_ID===legacy && !env.GAON_VILLAGE) return null;
  const village=env.GAON_VILLAGE;
  const project=env.VERCEL_PROJECT_ID;
  if (!/^[a-z][a-z0-9-]{1,39}$/.test(village??'') || !/^prj_[a-zA-Z0-9]+$/.test(project??'') ||
      !/^[a-f0-9]{64}$/.test(env.GAON_GATEWAY_SECRET??'') ||
      !['production','staging'].includes(env.GAON_TARGET) ||
      (env.VERCEL_ENV && env.VERCEL_ENV!=='production') ||
      (dedicated.has(project) && dedicated.get(project)!==env.GAON_TARGET) || project===legacy)
    throw Error('Invalid village deployment');
  return [village,env.GAON_TARGET,project].join('/');
}

export async function bindDatabase(db,env){
  const name=binding(env);
  if(!name)return;
  await db.query(`create table if not exists gaon_trial_01.deployment (
    singleton boolean primary key default true check(singleton), name text not null);
    revoke all on gaon_trial_01.deployment from public`);
  await db.query('insert into gaon_trial_01.deployment(name) values($1) on conflict do nothing',[name]);
  const {rows:[row]}=await db.query('select name from gaon_trial_01.deployment');
  if(row?.name!==name)throw Error('Database already belongs to another deployment');
}

// Awaited by pg before the pool lends out a new physical connection.
// Runtime credentials must be able to read the binding, never create it.
export async function verifyDatabase(client, env = process.env) {
  const expected = binding(env);
  if (!expected) return;
  const {rows} = await client.query('select name from gaon_trial_01.deployment');
  if (rows.length !== 1 || rows[0].name !== expected)
    throw Error('Unexpected deployment database');
}
