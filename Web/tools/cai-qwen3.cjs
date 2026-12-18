'use strict';
const fs=require('node:fs');
const path=require('node:path');
const {createHash}=require('node:crypto');
const {execFileSync}=require('node:child_process');
const {setTimeout:delay}=require('node:timers/promises');
const root=path.resolve(process.env.TEAMMATE_QWEN_DIR || path.join(__dirname,'..','.qwen3'));
const registry='https://registry.ollama.ai/v2/library/qwen3/blobs/sha256:';
const small=process.argv.includes('--small');
const modelHash=small?'3d0b790534fe4b79525fc3692950408dca41171676ed7e21db57af5c65ef6ab6':'85e4a5b7b8ef0e48af0e8658f5aaab9c2324c76c1641493f4d1e25fce54b18b9';
const licenseHash='d18a5cc71b84bc4af394a31116bd3932b42241de70c77d2b76d69a314ec8aa12';
const runtimeHash='71436f810fce3195ce5f90603184cc14da31f5401c60d1624ef8c723ff74a0cd';
const runtime='https://github.com/ggml-org/llama.cpp/releases/download/b13171/llama-b13171-bin-win-vulkan-x64.zip';
async function hash(file){
  const digest=createHash('sha256');
  for await(const data of fs.createReadStream(file))digest.update(data);
  return digest.digest('hex');
}
async function load(name,url,size,digest) {
  const dest=path.join(root,name);
  if(fs.existsSync(dest)){
    if(await hash(dest)===digest){console.log(name+' OK');return dest;}
    throw new Error(name+' có sẵn nhưng sai SHA-256. Hãy di chuyển tệp đó trước khi chạy lại.');
  }
  const temp=dest+'.partial';
  const fd=fs.openSync(temp,'w');
  const chunk=8*1024*1024;
  let next=0,completed=0;
  async function worker(){
    while(next<size){
      const from=next;
      next+=chunk;
      const to=Math.min(size,next)-1;
      for(let attempt=0;attempt<5;attempt++){
        try {
          const r=await fetch(url,{headers:{Range:'bytes='+from+'-'+to},signal:AbortSignal.timeout(90000)});
          if(!r.ok)throw new Error('HTTP '+r.status);
          if(r.status===206&&r.headers.get('content-range')!=='bytes '+from+'-'+to+'/'+size)throw new Error('Sai phạm vi tải');
          if(r.status===200 && size>chunk){await r.body.cancel();throw new Error('Máy chủ không hỗ trợ tải từng phần');}
          const bytes=Buffer.from(await r.arrayBuffer());
          if(bytes.length!==to-from+1)throw new Error('Thiếu dữ liệu');
          fs.writeSync(fd,bytes,0,bytes.length,from);
          completed+=bytes.length;
          if(completed===size||completed%(chunk*8)===0)console.log(name+' '+Math.floor(100*completed/size)+'%');
          break;
        }catch(e){
          if(attempt===4)throw e;
          await delay(500*(attempt+1));
        }
      }
    }
  }
  const workers=await Promise.allSettled([worker(),worker(),worker()]);
  fs.closeSync(fd);
  const error=workers.find(w=>w.status==='rejected');
  if(error)throw error.reason;
  if(await hash(temp)!==digest)throw new Error(name+' có mã kiểm tra không khớp');
  fs.renameSync(temp,dest);
  console.log(name+' SHA-256 OK');
  return dest;
}
async function setup(){
  if(process.platform!=='win32'||process.arch!=='x64')throw new Error('Yêu cầu Windows x64.');
  fs.mkdirSync(root,{recursive:true});
  const archive=await load('llama-b13171.zip',runtime,39010051,runtimeHash);
  fs.mkdirSync(path.join(root,'bin'),{recursive:true});
  if(!fs.existsSync(path.join(root,'bin','llama-server.exe')))execFileSync(path.join(process.env.SystemRoot,'System32','tar.exe'),['-xf',archive,'-C',path.join(root,'bin')],{windowsHide:true});
  await load('LICENSE-Qwen3.txt',registry+licenseHash,11338,licenseHash);
  await load(small?'qwen3-1.7b-q4_k_m.gguf':'qwen3-4b-instruct-q4_k_m.gguf',registry+modelHash,small?1359279776:2497280480,modelHash);
  console.log('Đã tải và kiểm tra Qwen3 '+(small?'1.7B':'4B'));
}
if(require.main===module)setup().catch(e=>{console.error('Không thể cài mô hình:',e.message,e.cause?.code||'');process.exitCode=1;});
module.exports={root,setup};
