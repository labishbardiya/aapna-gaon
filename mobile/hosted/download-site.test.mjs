import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';

const read = name => readFileSync(new URL('./gateway/public/'+name,import.meta.url),'utf8');
const html = read('index.html');

test('Hindi page offers the permanent Android link before JS or metadata loads',()=>{
  assert.match(html, /<html lang="hi">/);
  assert.match(html, /<a class="download" href="\/Gaon-Preview\.apk">/);
  assert.doesNotMatch(html, /releases\/download|\d+\.\d+\.\d+/);
  for (const [,path] of html.matchAll(/(?:src|href)="((?:site\/|favicon|apple-touch)[^"]+)"/g)) {
    assert.ok(read(path).length);
  }
});

test('language persists, updates follow the live manifest, errors leave the link usable',async()=>{
  for (const version of ['1.2.3','2.0.0','untrusted',null]) {
    const lang = {lang:'en',hidden:true,querySelector:()=>({}),addEventListener:(_,fn)=>lang.click=fn};
    const meta = {hidden:true};
    const root = {lang:'hi'};
    const elements = {'#language':lang,'#version':meta,'#feedback':{},'#share':{addEventListener(){}}};
    const storage = new Map();
    runInNewContext(read('site/home.js'),{
      document:{documentElement:root,querySelector:id=>elements[id]},
      localStorage:{getItem:key=>storage.get(key),setItem:(key,value)=>storage.set(key,value)},
      fetch:async url=>{
        if (!version) throw Error('unavailable');
        return {ok:url==='/preview.json',json:()=>({version})};
      },
    });
    await new Promise(resolve=>setImmediate(resolve));
    assert.equal(lang.hidden,false);
    lang.click();
    assert.equal(root.lang,'en');
    assert.equal(storage.get('gaon-language'),'en');
    lang.click();
    assert.equal(root.lang,'hi');
    if (version==='untrusted'||!version) assert.equal(meta.hidden,true);
    else assert.equal(meta.textContent,'v'+version);
  }
});
