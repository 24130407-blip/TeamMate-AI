'use strict';
const {createGateway}=require('./server.cjs');
const http=require('node:http');
const fs=require('node:fs');
const path=require('node:path');
const {spawn}=require('node:child_process');
const {setTimeout:delay}=require('node:timers/promises');
const work=path.resolve(__dirname,'../../tools');
const exe=path.join(work,'remote-tools/cloudflared.exe');
const ownerHost='127.0.0.1:18782',ownerURL='http://'+ownerHost;
const gateway=createGateway();
const localOnly=process.argv.includes('--local');
let url='',pendingURL='',status='Đang kiểm tra máy chủ…',tunnel,closing=false;
const expires=Date.now()+12*3600*1000;
function setStatus(next){if(status!==next)console.log(next);status=next;}
function stop(){
 if(closing)return;
 closing=true;
 url='';
 tunnel?.kill();
 gateway.server.close();
 gateway.server.closeAllConnections();
 owner.close();
 setTimeout(()=>process.exit(0),450);
}
const owner=http.createServer((req,res)=>{
 res.setHeader('Cache-Control','no-store');
 res.setHeader('Content-Security-Policy',"default-src 'self'; frame-ancestors 'none'; style-src 'unsafe-inline'; object-src 'none'; base-uri 'none'; form-action 'none'");
 res.setHeader('X-Frame-Options','DENY');
 res.setHeader('X-Content-Type-Options','nosniff');
 res.setHeader('Referrer-Policy','no-referrer');
 if(req.headers.host!==ownerHost||req.headers['cf-ray']||req.headers['x-forwarded-proto']||
    (req.headers.origin&&req.headers.origin!==ownerURL)){res.writeHead(403);return res.end();}
 if(req.method==='GET'&&['/','/panel.js'].includes(req.url)){
  res.setHeader('Content-Type',req.url==='/'?'text/html; charset=utf-8':'text/javascript; charset=utf-8');
  return res.end(fs.readFileSync(path.join(__dirname,req.url==='/'?'owner.html':'panel.js')));
 }
 if(req.method!=='POST'||req.headers['x-owner']!=='TeamMate'||req.headers.origin!==ownerURL){
  res.writeHead(403);return res.end();
 }
 res.setHeader('Content-Type','application/json; charset=utf-8');
 if(req.url==='/stop'){res.end('{}');return setTimeout(stop,100);}
 if(/^\/rotate\/[0-3]$/.test(req.url))gateway.rotate(Number(req.url.at(-1)));
 res.end(JSON.stringify({members:gateway.codes(),url,status,expires}));
});
owner.on('error',e=>{console.error(e.code);stop();});
async function verifyPublic(){
 if(closing||!pendingURL)return;
 for(let i=0;i<15;i++){
  try{
   const r=await fetch(pendingURL+'/manifest.json',{signal:AbortSignal.timeout(7000),redirect:'error',cache:'no-store'});
   if(r.ok&&(await r.json()).name==='TeamMate AI'){
    url=pendingURL;setStatus('Đã kiểm tra đường dẫn Internet');return;
   }
   console.log('HTTPS',r.status);
  }catch(e){console.log('HTTPS',e.cause?.code||e.name);}
  await delay(2500);
 }
 if(!closing&&pendingURL){url=pendingURL;setStatus('Đã nối Cloudflare, cần kiểm tra thêm trên điện thoại');}
}
function startTunnel(){
 if(!fs.existsSync(exe))throw Error('Thiếu cloudflared trong tools/remote-tools.');
 const digest=require('node:crypto').hash('sha256',fs.readFileSync(exe));
 if(digest!=='d0e5ea55d46d0d28e5b55029f5a960b08751594634eb75e43652aeeb0082bcba')throw Error('Cần kiểm tra lại bản cloudflared.');
 setStatus('Đang kết nối Cloudflare…');
 tunnel=spawn(exe,['tunnel','--no-autoupdate','--protocol','http2','--url','http://127.0.0.1:'+gateway.port],{stdio:['ignore','pipe','pipe'],windowsHide:true,cwd:work});
 let connected=false;
 function read(data){
  for(const line of data.toString().split('\n')){
   const match=line.match(/https:\/\/[a-z0-9-]+\.trycloudflare\.com\b/i);
   if(match&&!pendingURL){pendingURL=match[0];gateway.setHost(new URL(pendingURL).host);}
   if(line.includes('Registered tunnel connection')&&!connected){
    connected=true;setStatus('Đang xác minh đường dẫn HTTPS…');verifyPublic();
   }
   if(line.includes('ERR')||line.includes('failed to request quick Tunnel')||line.includes('Incorrect Usage')){
    console.log(line.replace(/https?:\/\/\S+/g,'[URL]').slice(0,290));
   }
  }
 }
 tunnel.stdout.on('data',read);tunnel.stderr.on('data',read);
 tunnel.on('error',e=>{console.error(e.code);});
 tunnel.on('exit',code=>{if(!closing){url='';pendingURL='';setStatus('Cloudflare đã ngắt. Tắt chia sẻ rồi mở lại để thử lại.');console.log('Tunnel exit',code);}});
}
async function start(){
 try{await gateway.listen();}catch(e){console.error('Cổng đang bận. Kiểm tra '+ownerURL);process.exit(1);}
 owner.listen(18782,'127.0.0.1');
 console.log('Quản lý trên laptop tại '+ownerURL);
 setTimeout(stop,Math.max(1,expires-Date.now()));
 let ready;
 try{ready=await gateway.verify();}catch(e){
  if(process.argv.includes('--start-backend')){
   setStatus('Đang mở máy chủ TeamMate trên laptop…');
   const child=spawn(process.execPath,[path.join(work,'start-teammate.cjs')],{detached:true,stdio:'ignore',windowsHide:true,cwd:work});
   child.unref();
   for(let i=0;i<80;i++){await delay(3000);try{ready=await gateway.verify();break;}catch{}}
  }
 }
 if(!ready){setStatus('Chưa có nhóm 4 người. Hãy kiểm tra Chay-TeamMate.cmd rồi mở lại.');return;}
 console.log('Sẵn sàng',ready);
 if(localOnly)setStatus('Chỉ chạy trên laptop');else startTunnel();
}
process.on('SIGINT',stop);process.on('SIGTERM',stop);
start().catch(e=>{console.log(e.message);stop();});
