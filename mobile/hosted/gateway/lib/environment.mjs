const origins = new Map([
  ['pilot', 'https://aapno-gaon-pilot-152467ab.vercel.app'],
  ['staging', 'https://aapna-gaon-api-staging.vercel.app'],
  ['production', 'https://aapna-gaon-api-production.vercel.app'],
]);

export function upstreamOrigin(env = process.env) {
  const stage = env.GAON_TARGET ?? 'pilot';
  if (env.VERCEL_PROJECT_ID==='prj_c4jY7iJFDSHVmYzWGHR1HZnaqKJ9' && stage!=='staging')
    throw Error('Staging requires its own API');
  if (!origins.has(stage) || (env.VERCEL_ENV && env.VERCEL_ENV !== 'production' && stage !== 'staging'))
    throw Error('Unsafe gateway target');
  return origins.get(stage);
}

export function allowDelivery(env = process.env) {
  return env.VERCEL_ENV === 'production' && env.VERCEL_PROJECT_ID === 'prj_JUwOc9QH8FxfdySV6zO6K4wWvQFb'
    && upstreamOrigin(env) !== origins.get('staging');
}

// Staging has a separate credential for test clients. It is never sent upstream.
export function stageAccess(headers,env=process.env){
  if(env.GAON_TARGET!=='staging')return headers['x-gaon-test']===undefined;
  return /^[0-9a-f]{64}$/.test(env.GAON_TEST_SECRET??'') &&
    headers['x-gaon-test']===env.GAON_TEST_SECRET;
}
