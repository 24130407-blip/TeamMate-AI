'use strict';
const fs=require('node:fs');
const path=require('node:path');
const {spawn}=require('node:child_process');
const {setTimeout:delay}=require('node:timers/promises');
const {root}=require('./cai-qwen3.cjs');
const large=fs.existsSync(path.join(root,'qwen3-4b-instruct-q4_k_m.gguf')) && process.env.TEAMMATE_QWEN_SIZE!=='1.7b';
const size=large?'4b':'1.7b';
const host='127.0.0.1', port=large?18674:18673, alias='teammate-qwen3-'+size;
const model=path.join(root,large?'qwen3-4b-instruct-q4_k_m.gguf':'qwen3-1.7b-q4_k_m.gguf');
const executable=path.join(root,'bin','llama-server.exe');
async function ready(){
  try {
    const response=await fetch('http://'+host+':'+port+'/v1/models',{signal:AbortSignal.timeout(1400),redirect:'error'});
    return response.ok && (await response.json()).data.some(m=>m.id===alias);
  }catch{return false;}
}
async function start(){
  if(await ready())return;
  if(!fs.existsSync(model)||!fs.existsSync(executable)) throw new Error('Chưa cài mô hình. Chạy node tools/cai-qwen3.cjs trước.');
  const args=['-m',model,'--host',host,'--port',String(port),'--alias',alias,
    '--offline','--cors-origins','localhost','--no-cors-credentials','--no-webui','--no-slots','--no-mmproj','--ctx-size','8192','--parallel','1',
    '--threads','6','--reasoning','off','--sleep-idle-seconds','600','--verbosity','2'];
  const fd=fs.openSync(path.join(root,'server.log'),'a');
  let spawnError;
  const env={...process.env};
  for(const key of Object.keys(env))if(/^(LLAMA_ARG_|OPENAI_|FIREBASE_|GOOGLE_|HF_TOKEN)/.test(key))delete env[key];
  const child=spawn(executable,args,{cwd:root,stdio:['ignore',fd,fd],windowsHide:true,detached:true,env});
  child.once('error',e=>{spawnError=e;});
  child.unref();
  fs.closeSync(fd);
  for(let cycle=0;cycle<120;cycle++){
    await delay(500);
    if(await ready()) return;
    if(spawnError||child.exitCode!==null)break;
  }
  throw new Error('Qwen3 chưa sẵn sàng. Xem server.log trong thư mục mô hình.');
}
if(require.main===module)start().then(()=>console.log('Qwen3 '+size.toUpperCase()+' đã sẵn sàng trên máy này.')).catch(e=>{console.error(e.message);process.exitCode=1;});
module.exports={start,ready,size};
