// Only stage or verify artifacts. Never publish a manifest ahead of its APK.
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync, mkdirSync, copyFileSync } from 'node:fs';
import { join } from 'node:path';
import {requireBuild,requirePublished,requireRollback} from './release-checks.mjs';
import assert from 'node:assert/strict';

const [mode,apk,directory] = process.argv.slice(2);
const base = 'https://aapno-gaon-mobile-pilot.vercel.app/';
const run=(command,...args)=>execFileSync(command,args,{encoding:'utf8'});
const digest=data=>createHash('sha256').update(data).digest('hex');
function inspect(apk) {
  const sha=digest(readFileSync(apk));
  const metadata=run('aapt2','dump','badging',apk);
  const [,code,version]=metadata.match(/^package: name='in\.aapnogaon\.preview' versionCode='(\d+)' versionName='(\d+\.\d+\.\d+)'/)??[];
  assert.ok(version,'Invalid application ID or version');
  const certs=run('apksigner','verify','--print-certs',apk);
  assert.deepEqual([...certs.matchAll(/^Signer #\d+ certificate SHA-256 digest: (\w+)$/gm)].map(m=>m[1]),
    ['f3a50ce6b3c7d79c72af1d48374c12a56fa312170a27627cb13a56330c823834']);
  const versionCode=Number(code);
  return {version,versionCode,sha256:sha};
}

function inspectBundle(dir) {
  const actual=inspect(join(dir,'Gaon-Preview.apk'));
  const manifest=JSON.parse(readFileSync(join(dir,'preview.json'),'utf8'));
  assert.deepEqual(manifest,actual,'Staged manifest differs from the signed APK');
  return actual;
}

if(mode==='rollback-check'){
  const previous=inspectBundle(apk);
  const candidate=inspectBundle(directory);
  requireRollback(previous,candidate);
  console.log({mode,previous:previous.versionCode,candidate:candidate.versionCode});
} else {
  const {version,versionCode,sha256:sha}=inspect(apk);
  const code=String(versionCode);
  const current=JSON.parse(run('curl','-fsS','--max-time','20',base+'preview.json'));
  if(mode==='stage'){
    assert.ok(versionCode>current.versionCode,'Version code must increase');
    assert.equal(run('git','status','--porcelain').trim(),'','Stage from a clean checkout');
    const head=run('git','rev-parse','HEAD').trim();
    assert.equal(run('git','ls-remote','origin','refs/heads/main').split(/\s/)[0],head);
    const runsFor=workflow=>JSON.parse(run('gh','run','list','--workflow',workflow,'--branch','main','--event','push',
      '--commit',head,'--json','conclusion,headSha'));
    requireBuild(runsFor,head);
    const source=readFileSync(new URL('../../pubspec.yaml',import.meta.url),'utf8');
    assert.equal(source.match(/^version: (.+)$/m)?.[1],version+'+'+code);
    mkdirSync(directory,{recursive:false,mode:0o700});
    const dest=join(directory,'Gaon-Preview.apk');
    copyFileSync(apk,dest);
    assert.equal(digest(readFileSync(dest)),sha);
    writeFileSync(join(directory,'preview.json'),JSON.stringify({versionCode,version,sha256:sha})+'\n');
  } else if(mode==='verify'){
    const release=JSON.parse(run('gh','api','repos/{owner}/{repo}/releases/tags/v'+version));
    requirePublished(current,release,{versionCode,version,sha256:sha});
    const res=await fetch(base+'Gaon-Preview.apk',{redirect:'error',signal:AbortSignal.timeout(90000)});
    assert.equal(res.status,200);
    assert.equal(digest(new Uint8Array(await res.arrayBuffer())),sha);
  } else throw Error('Use stage APK NEW_DIRECTORY or verify APK');
  console.log({mode,version,versionCode,sha});
}
