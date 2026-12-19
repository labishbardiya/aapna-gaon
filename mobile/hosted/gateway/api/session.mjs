// Optional aggregate signal. Never log a body, identifier, stack trace or headers.
export default function session(req,res) {
  res.setHeader('Cache-Control','no-store');
  const result=req.body?.previous;
  if (process.env.GAON_METRICS!=='1' || req.method!=='POST' ||
      !['error','clear'].includes(result)) return res.status(400).end();
  console.info(JSON.stringify({metric:'previous_flutter_session',result}));
  return res.status(204).end();
}
