// One zero-byte blob per deployment. No request identifiers or resident data.
// A writer arms recovery BEFORE commit. Readers never clear another writer's signal.
export function wake(env=process.env, request=fetch, now=Date.now) {
  const url=env.GAON_WAKE_URL;
  function enabled(){
    if (!url) return false;
    try {
      // Switch to unconditional polling before the credential expires.
      return Date.parse(new URL(url).searchParams.get('se'))-now()>86400000;
    } catch {return false;}
  }
  async function access(method) {
    const u=new URL(url);
    if (!['production','staging'].includes(env.GAON_TARGET) ||
        u.protocol!=='https:' || !/^[a-z0-9]+\.blob\.core\.windows\.net$/.test(u.host) ||
        u.pathname!=='/gaon-recovery/'+env.GAON_TARGET) throw Error('Invalid recovery target');
    const r=await request(u,{method,redirect:'error',cache:'no-store',signal:AbortSignal.timeout(2000),
      ...(method==='PUT'?{headers:{'x-ms-blob-type':'BlockBlob'},body:''}:{})});
    if (!r.ok) throw Error('Marker unavailable');
    return r;
  }
  return {
    async arm(){
      if (!enabled()) return;
      for(let attempt=0;attempt<2;attempt++){
        try {await access('PUT');return;} catch {}
      }
      // Roll back instead of acknowledging an unmonitored emergency request.
      throw Error('Recovery marker unavailable');
    },
    async idle(){
      if (!enabled() || new Date(now()).getUTCMinutes()%30===0) return false;
      try {
        const r=await access('HEAD');
        const age=Date.parse(r.headers.get('date'))-Date.parse(r.headers.get('last-modified'));
        return Number.isFinite(age) && age>30*60000;
      } catch {return false;}
    },
  };
}
