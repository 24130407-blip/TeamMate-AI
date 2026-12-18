'use strict';
const {spawn}=require('node:child_process');
const path=require('node:path');
const {setTimeout:delay}=require('node:timers/promises');
const owner='http://127.0.0.1:18782/';
async function running(){
 try{const r=await fetch(owner,{signal:AbortSignal.timeout(1600)});return r.ok&&(await r.text()).includes('Quản lý chia sẻ · TeamMate AI');}catch{return false;}
}
function show(){
 console.log('Quản lý mã riêng và tắt chia sẻ tại '+owner);
 if(!process.argv.includes('--check'))spawn('powershell.exe',['-NoProfile','-Command',"Start-Process -FilePath 'http://127.0.0.1:18782/'"],{stdio:'ignore',windowsHide:true}).unref();
}
async function open(){
 if(await running()){show();return;}
 if(process.argv.includes('--check'))throw Error('Chưa chạy.');
 console.log('Giữ cửa sổ này mở. Khi kết thúc, chọn Tắt chia sẻ trên trang quản lý.');
 const child=spawn(process.execPath,[path.join(__dirname,'share.cjs')],{windowsHide:true,stdio:'inherit'});
 process.on('SIGINT',()=>{});
 child.on('exit',c=>{process.exitCode=c||0;});
 for(let i=0;i<25;i++){await delay(400);if(await running()){show();return;}if(child.exitCode!=null)break;}
 throw Error('Không kết nối được trang quản lý.');
}
open().catch(e=>{console.error(e.message);process.exitCode=1;});
