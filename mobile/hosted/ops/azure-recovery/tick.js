// The timer cannot choose an arbitrary URL, even through an HTTP redirect.
const gateways=new Map([
  ['staging','https://aapna-gaon-gateway-staging.vercel.app/api/drain'],
  ['production','https://aapno-gaon-mobile-pilot.vercel.app/api/drain'],
]);

exports.tick=async function tick(env,request,log){
  const url=gateways.get(env.GAON_TARGET);
  const token=env.GAON_WORKER_TOKEN;
  if(!url || !token || token.length<32) throw Error('Missing recovery configuration');
  let counters;
  try {
    const response=await request(url,{
      method:'GET',redirect:'error',signal:AbortSignal.timeout(65000),
      headers:{authorization:'Bearer '+token,'x-gaon-monitor':'v1'},
    });
    if(response.status!==200) throw Error();
    counters=await response.json();
  } catch {
    throw Error('Recovery gateway unavailable or incompatible');
  }
  const {failures,outstanding,overdue}=counters??{};
  if (![failures,outstanding,overdue].every(n=>Number.isSafeInteger(n)&&n>=0))
    throw Error('Invalid recovery response');
  const target=env.GAON_TARGET==='production'?'pilot':'staging';
  log(JSON.stringify({metric:'gaon_recovery',target,observedAt:Date.now(),failures,outstanding,overdue}));
  if(failures>0 || overdue>180) throw Error('Alert delivery requires attention');
};
