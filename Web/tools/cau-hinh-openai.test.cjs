'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const os=require('node:os');
const {PassThrough}=require('node:stream');
const {readHidden,mergeSecret,saveLocal,probe}=require('./cau-hinh-openai.cjs');

test('local-only prompt accepts input, supports cancellation, rejects pipes',async()=>{
  const input=new PassThrough();
  assert.throws(()=>readHidden(input),/tty/);
  input.isTTY=true;
  input.setRawMode=active=>{input.isRaw=active;};
  const result=readHidden(input);
  assert.equal(input.isRaw,true);
  input.write('hello\r');
  assert.equal(await result,'hello');
  assert.equal(input.isRaw,false);
  const cancel=readHidden(input);
  input.write('\u0003');
  assert.equal(await cancel,'');
  input.end();
});

test('updates one line, preserves unrelated options and leaves no temporary files',()=>{
  const root=fs.mkdtempSync(path.join(os.tmpdir(),'teammate-setup-'));
  const target=path.join(root,'.secret.local');
  try {
    fs.writeFileSync(target,'# options\nOTHER=unchanged\n');
    saveLocal(root,'first');
    saveLocal(root,'next');
    assert.equal(fs.readFileSync(target,'utf8'),'OPENAI_API_KEY=next\n# options\nOTHER=unchanged\n');
    assert.deepEqual(fs.readdirSync(root),['.secret.local']);
    assert.throws(()=>mergeSecret('OPENAI_API_KEY=\nOPENAI_API_KEY=',''),/duplicate/);
  } finally {fs.rmSync(target,{force:true});fs.rmdirSync(root);}
});

test('no group content in validation, handles success, bad format, invalid access and quota',async()=>{
  const ok=await probe('',async(url,options)=>{
    assert.equal(url,'https://api.openai.com/v1/chat/completions');
    assert.equal(options.redirect,'error');
    const body=JSON.parse(options.body);
    assert.equal(body.store,false);
    assert.equal(body.model,'gpt-4.1-mini');
    assert.deepEqual(body.messages,[{role:'user',content:'Reply only with a JSON object containing ok set to true.'}]);
    return Response.json({choices:[{message:{content:'{"ok":true}'}}]});
  });
  assert.equal(ok,200);
  for(const status of [401,403,429,503]){
    assert.equal(await probe('',async()=>new Response(null,{status})),status);
  }
  assert.equal(await probe('',async()=>Response.json({choices:[]})),0);
});
