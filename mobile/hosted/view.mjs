import { upstreamOrigin } from './gateway/lib/environment.mjs';
import { sign } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { execFile } from 'node:child_process';
import { randomBytes } from 'node:crypto';
const secret = readFileSync('upstream', 'utf8').trim();
const key = readFileSync('view.pem');
async function read(issue = false) {
  const time = Date.now().toString();
  const r = await fetch(upstreamOrigin() + '/api/monitor', {
    method: 'POST',
    redirect: 'error',
    signal: AbortSignal.timeout(20000),
    headers: {
      'x-vercel-protection-bypass': secret,
      'x-time': time,
      'x-operation': issue ? 'issue' : 'read',
      'x-proof': sign(null, Buffer.from((issue ? 'issue-trial:' : 'read-trial:') + time), key).toString(
        'base64',
      ),
    },
  });
  if (!r.ok) throw Error('Monitor unavailable ' + r.status);
  return r.json();
}
const escape = (s) => String(s).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
function page(rows) {
  return `<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="refresh" content="30">
 <title>Aapna Gaon · Pilot uploads</title><style>
 body{font:17px system-ui;color:#183047;background:#faf8f3;margin:4vh auto;max-width:860px;padding:0 5%}
 article{background:white;border:1px solid #e6e3db;border-radius:16px;padding:20px;margin:18px 0;overflow-wrap:anywhere}
 h1,h2{margin:8px 0}h2{font-size:20px}strong{color:#b74420}small{color:#506779}
 img{width:auto;max-width:100%;max-height:50vh;border-radius:10px}p{white-space:pre-wrap}
 </style><strong>AAPNA GAON · PRIVATE PILOT</strong><h1>Latest uploads</h1>
 <small>Last eight reports · Checked at ${new Date().toLocaleTimeString('en-IN')} · Refreshes every 30 seconds</small>
 ${
   rows
     .map(
       (
         x,
       ) => `<article><small>${escape(new Date(x.created).toLocaleString('en-IN'))} · ${escape(x.ticket)}</small>
 <h2>${escape(x.village)} · ${escape(x.category)}</h2>
 <strong>${escape(x.visibility.replaceAll('_', ' '))} · ${escape(x.status)}</strong>
 <p>${escape(x.description)}</p><p>${escape(x.landmark)}</p>
 ${x.image ? `<img alt="Attached photo" src="data:image/jpeg;base64,${x.image}">` : 'No photo attached'}</article>`,
     )
     .join('') || '<p>No reports yet.</p>'
 }</html>`;
}
const path = '/' + randomBytes(24).toString('hex');
const server = createServer(async (req, res) => {
  res.setHeader('Cache-Control', 'private, no-store');
  res.setHeader(
    'Content-Security-Policy',
    "default-src 'none'; img-src data:; style-src 'unsafe-inline'; frame-ancestors 'none'",
  );
  res.setHeader('Referrer-Policy', 'no-referrer');
  if (
    req.headers.host !== '127.0.0.1:' + server.address().port ||
    req.method !== 'GET' ||
    req.url !== path
  )
    return res.writeHead(404).end();
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  try {
    res.end(page(await read()));
  } catch {
    res
      .writeHead(503)
      .end('<meta http-equiv="refresh" content="30">Could not refresh uploads. Retrying in 30 seconds.');
  }
});
if (process.argv.includes('--admin')) {
  const { code } = await read(true);
  console.log('Pilot admin@pilot.local · Code valid once for five minutes', code);
} else if (process.argv.includes('--check')) {
  const rows = await read();
  console.log('Recent reports', rows.length, 'with photos', rows.filter((x) => x.image).length);
  if (rows.length && !page(rows).includes(rows[0].ticket)) throw Error('Missing latest report');
} else
  server.listen(0, '127.0.0.1', () => {
    console.log('Private pilot viewer is running. Press Control+C to close it.');
    execFile('open', ['http://127.0.0.1:' + server.address().port + path]);
  });
