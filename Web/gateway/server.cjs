'use strict';
const http=require('node:http');
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
const zlib=require('node:zlib');
const {summarize}=require('../functions/domain');
const loop='127.0.0.1';
const id=()=>crypto.randomBytes(24).toString('base64url');
const max=20*1024*1024;
const allowed=new Set(('home team chatItem presence groupMessages documents teamChat preferences messageAction sendGroupMessage '+
 'saveProject project saveTask task move comment postReport shareReport chat confirm checklist submitReport decideReport publishAttachment downloadChatFile profile markNotifications').split(' '));
const base=path.resolve(__dirname,fs.existsSync(path.resolve(__dirname,'../build/web/index.html'))?'../build/web':'../dist');
const types={html:'text/html; charset=utf-8',js:'text/javascript; charset=utf-8',json:'application/json',png:'image/png',ico:'image/x-icon',ttf:'font/ttf',otf:'font/otf',wasm:'application/wasm',bin:'application/octet-stream',frag:'application/octet-stream',woff2:'font/woff2'};
function fail(status=403,message='Không có quyền truy cập nội dung này.',code='permission-denied'){
 throw Object.assign(new Error(message),{status,code});
}
function headers(res){
 res.setHeader('Cache-Control','private, no-store');
 res.setHeader('X-Frame-Options','DENY');
 res.setHeader('X-Content-Type-Options','nosniff');
 res.setHeader('Referrer-Policy','no-referrer');
 res.setHeader('X-Robots-Tag','noindex, nofollow');
 res.setHeader('Permissions-Policy','camera=(), geolocation=(), microphone=(self)');
 res.setHeader('Content-Security-Policy',"default-src 'self'; base-uri 'self'; object-src 'none'; frame-ancestors 'none'; script-src 'self' 'wasm-unsafe-eval' blob:; connect-src 'self' blob:; style-src 'self' 'unsafe-inline'; img-src 'self' blob: data:; font-src 'self' data:; media-src 'self' blob:; worker-src 'self' blob:; form-action 'none'");
}
function send(res,data,status=200){
 res.writeHead(status,{'Content-Type':'application/json; charset=utf-8'});
 res.end(JSON.stringify(data));
}
function assets(){
 const files=new Map();
 for(const name of fs.readdirSync(base,{recursive:true})){
  const ext=path.extname(name).slice(1);
  if(!Object.hasOwn(types,ext)||name.endsWith('.map')||!fs.statSync(path.join(base,name)).isFile())continue;
  const url='/'+name.split(path.sep).join('/');
  files.set(url,{file:path.join(base,name),mime:types[ext]});
 }
 if(!files.has('/index.html'))throw Error('Chưa có bản web.');
 return (req,res,url)=>{
  const a=files.get(url==='/'?'/index.html':url);
  if(!a || !['GET','HEAD'].includes(req.method))fail(404);
  if(!a.raw)a.raw=fs.readFileSync(a.file);
  const gz=a.raw.length>2048&&/\bgzip\b/.test(req.headers['accept-encoding']||'');
  if(gz&&!a.gz)a.gz=zlib.gzipSync(a.raw,{level:5});
  const out=gz?a.gz:a.raw;
  if(gz)res.setHeader('Content-Encoding','gzip');
  if(a.raw.length>2048)res.setHeader('Cache-Control','public, max-age=1800');
  res.writeHead(200,{'Content-Type':a.mime,'Content-Length':out.length,Vary:'Accept-Encoding'});
  res.end(req.method==='GET'?out:undefined);
 };
}
async function body(req,limit){
 if(Number(req.headers['content-length'])>limit)fail(413);
 const parts=[];let n=0;
 for await(const b of req){n+=b.length;if(n>limit)fail(413);parts.push(b);}
 return Buffer.concat(parts);
}
async function input(req,limit=200000){
 if(!/^application\/json\b/i.test(req.headers['content-type']||''))fail(415);
 const b=await body(req,limit);
 try{
  const o=JSON.parse(b.toString(),(k,v)=>{
   if(['__proto__','constructor','prototype','@type'].includes(k))throw Error();
   return v;
  });
  if(o&&typeof o==='object'&&!Array.isArray(o))return o;
 }catch{}
 fail(400,'Định dạng yêu cầu chưa đúng.','invalid-argument');
}
function createGateway(qa=false){
 const port=qa?18783:18781;
 const auth='http://127.0.0.1:'+(qa?19099:9099)+'/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-key';
 const fn='http://127.0.0.1:'+(qa?15001:5001)+'/demo-teammate/us-central1/';
 const storage='http://127.0.0.1:'+(qa?19199:9199)+'/v0/b/demo-teammate.appspot.com/o';
 const staticFiles=assets();
 const users=['bao','linh','hiep','uyen'].map((alias,i)=>({
   alias,name:['Bảo','Linh','Hiệp','Uyên'][i],email:alias+'@teammate.test',code:id(),version:0
 }));
 const {accountPassword}=require('../../tools/accounts.cjs');
 let teamId,publicHost='';
 const sessions=new Map(),quota=new Map();
 function rotate(index){
   const u=users[index];u.version++;u.code=id();
   for(const [k,s] of sessions)if(s.user===u)sessions.delete(k);
 }
 function throttle(key,n){
  const now=Date.now();
  let item=quota.get(key);
  if(!item||now>=item.end){item={end:now+60000,count:0};quota.set(key,item);}
  if(++item.count>n)fail(429,'Thử lại sau một phút nhé.','resource-exhausted');
  if(quota.size>1000)for(const [k,v] of quota)if(v.end<now)quota.delete(k);
 }
 async function authorize(u){
  if(u.authUntil>Date.now())return;
  const password=accountPassword(u.alias);
  if(!password)throw Error('Thiếu cấu hình tài khoản mẫu.');
  const r=await fetch(auth,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email:u.email,password,returnSecureToken:true}),signal:AbortSignal.timeout(8000)});
  const a=await r.json();
  if(!r.ok||!a.idToken||a.email!==u.email||(u.uid&&u.uid!==a.localId))throw Error('Chưa đăng nhập được tài khoản '+u.name);
  u.uid=a.localId;u.token=a.idToken;u.authUntil=Date.now()+45*60000;
 }
 async function call(u,fields,method='workspace',again=true){
  await authorize(u);
  const r=await fetch(fn+method,{method:'POST',headers:{Authorization:'Bearer '+u.token,'Content-Type':'application/json'},body:JSON.stringify({data:fields}),signal:AbortSignal.timeout(method==='assistant'?93000:50000)});
  const v=await r.json();
  if(!r.ok||v.error){
   const code=(v.error?.status||'INTERNAL').toLowerCase().replaceAll('_','-');
   if(code==='unauthenticated')u.authUntil=0;
   const safeRead=method==='workspace'&&['home','team','groupMessages','chatItem','documents','task','project','chat','teamChat'].includes(fields.action);
   if(again&&safeRead&&['internal','aborted','unavailable','unauthenticated'].includes(code)){
    await new Promise(resolve=>setTimeout(resolve,400));
    return call(u,fields,method,false);
   }
   if(['failed-precondition','invalid-argument','already-exists','resource-exhausted','not-found'].includes(code))fail(400,v.error.message.slice(0,280),code);
   if(code==='permission-denied')fail();
   fail(503,'Không thể xử lý lúc này. Hãy thử lại.','unavailable');
  }
  return v.result;
 }
 function onlyTeam(h){
  h.teams=h.teams.filter(t=>t.id===teamId);
  if(!h.teams.length)fail();
  for(const k of ['tasks','projects','notifications','activity'])h[k]=h[k].filter(t=>t.teamId===teamId&&!t.inviteCode);
  h.summary=summarize(h.tasks);
  if(h.profile)h.profile={fullName:h.profile.fullName,avatarUrl:h.profile.avatarUrl,skills:h.profile.skills,readReminders:(h.profile.readReminders||[]).filter(v=>h.tasks.some(t=>v.includes(t.id)))};
  return h;
 }
 async function verify(){
  for(const u of users)await authorize(u);
  const h=await call(users[0],{action:'home'});
  const t=h.teams.find(t=>t.name==='Nhóm phát triển TeamMate AI' && t.role==='leader' && t.roster.length===4&&users.every(u=>t.roster.some(m=>m.id===u.uid)));
  if(!t)throw Error('Cần đúng nhóm có Bảo là trưởng nhóm và ba thành viên.');
  teamId=t.id;
  const caps=await call(users[0],{mode:'capabilities'},'assistant');
  if(!caps.localDemo||caps.engine==='openai') throw Error('Chỉ cho phép trợ lý chạy cục bộ.');
  return {members:users.length,engine:caps.engine,tasks:onlyTeam(h).tasks.length,done:h.summary.counts.done};
 }
 const publicUser=u=>({uid:u.uid,email:u.email,name:u.name});
 function validAvatar(p){
  const parts=String(p).split('/');
  return parts.length===3&&parts[0]==='avatars'&&users.some(u=>u.uid===parts[1])&&/^[\w-]{1,100}\.(jpe?g|png|webp)$/i.test(parts[2]);
 }
 async function binary(req,res,u,route,query){
  await authorize(u);
  if(req.method==='GET'){
   let r;
   if(route==='avatar'){
    const key=query.get('path');
    if(!validAvatar(key))fail();
    r=await fetch(storage+'/'+encodeURIComponent(key)+'?alt=media',{headers:{Authorization:'Firebase '+u.token},redirect:'error',signal:AbortSignal.timeout(15000)});
   }else{
    if(!/^file\/[\w-]{1,128}$/.test(route))fail(404);
    r=await fetch(fn+'downloadAttachment?'+new URLSearchParams({teamId,fileId:route.slice(5)}),{headers:{Authorization:'Bearer '+u.token},redirect:'error',signal:AbortSignal.timeout(60000)});
   }
   if(!r.ok)fail();
   const bytes=await r.bytes();
   if(bytes.length>max)fail(413);
   const mime=r.headers.get('content-type');
   const avatar=route==='avatar'&&/^image\/(jpeg|png|webp)$/.test(mime);
   res.writeHead(200,{'Content-Type':avatar?mime:'application/octet-stream','Content-Disposition':avatar?'inline':'attachment'});
   return res.end(bytes);
  }
  if(req.headers['content-type']!=='application/octet-stream')fail(415);
  throttle('upload'+u.uid,10);
  const avatar=route==='avatar';
  if(!avatar&&!/^upload\/[\w-]{8,100}$/.test(route))fail();
  const bytes=await body(req,avatar?max/4:max);
  if(!bytes.length)fail(400);
  const hex=bytes.subarray(0,12).toString('hex');
  const ext=hex.startsWith('ffd8ff')?'jpeg':hex.startsWith('89504e470d0a1a0a')?'png':hex.startsWith('52494646')&&hex.endsWith('57454250')?'webp':null;
  if(avatar&&!ext)fail(400);
  const key=avatar?'avatars/'+u.uid+'/'+id()+'.'+ext:'incoming/'+u.uid+'/'+route.slice(7);
  const r=await fetch(storage+'?name='+encodeURIComponent(key),{method:'POST',headers:{Authorization:'Firebase '+u.token,'Content-Type':avatar?'image/'+ext:'application/octet-stream','X-Goog-Upload-Protocol':'raw'},body:bytes,signal:AbortSignal.timeout(40000)});
  if(!r.ok)fail();
  const meta=await r.json();
  send(res,avatar?{url:'http://10.0.2.2:9199/v0/b/demo-teammate.appspot.com/o/'+encodeURIComponent(key)+'?alt=media&token='+encodeURIComponent(meta.downloadTokens||'')}:{ok:true});
 }

 async function handler(req,res){
  headers(res);
  const host=req.headers.host;
  const local=host===loop+':'+port&&!req.headers['cf-ray']&&!req.headers['x-forwarded-proto'];
  if(!local&&(!publicHost||host!==publicHost||req.headers['x-forwarded-proto']!=='https'))fail();
  if(!req.url.startsWith('/')||req.url.startsWith('//'))fail();
  const url=new URL(req.url,'http://localhost');
  if(!url.pathname.startsWith('/api/'))return staticFiles(req,res,url.pathname);
  const route=url.pathname.slice(5);
  const avatarGet=req.method==='GET'&&route==='avatar';
  if((!avatarGet && req.headers['x-teammate-client']!=='web')||!['GET','POST'].includes(req.method))fail();
  if(req.headers.origin&&req.headers.origin!==(local?'http://':'https://')+host)fail();
  if(req.headers['sec-fetch-site']&&req.headers['sec-fetch-site']!=='same-origin')fail();
  const cookieName=local?'tm_local':'__Host-tm';
  const token=req.headers.cookie?.split(/;\s*/).find(x=>x.startsWith(cookieName+'='))?.split('=')[1];
  function setCookie(value,age){
   res.setHeader('Set-Cookie',cookieName+'='+value+'; Path=/; Max-Age='+age+'; HttpOnly; SameSite=Strict'+(local?'':'; Secure'));
  }
  if(route==='login'&&req.method==='POST'){
   throttle('login',120);
   throttle('ip'+(req.headers['cf-connecting-ip']||'local'),18);
   const data=await input(req,512);
   const code=Buffer.from(typeof data.code==='string'?data.code:'');
   const u=users.find(p=>code.length===p.code.length&&crypto.timingSafeEqual(code,Buffer.from(p.code)));
   if(!u)fail(401,'Mã không đúng hoặc đã hết hạn. Hãy xin mã mới từ Bảo.','unauthenticated');
   const version=u.version;
   await call(u,{action:'team',teamId});
   if(version!==u.version)fail();
   const key=id();
   sessions.delete(token);
   for(const [k,v] of sessions)if(v.until<Date.now())sessions.delete(k);
   const prev=Array.from(sessions).filter(([,s])=>s.user===u);
   if(prev.length>=5)sessions.delete(prev[0][0]);
   sessions.set(key,{user:u,host,until:Date.now()+8*3600000});
   setCookie(key,28800);return send(res,publicUser(u));
  }
  if(route==='logout'&&req.method==='POST'){sessions.delete(token);setCookie('',0);return send(res,{});}
  const s=sessions.get(token);
  if(!s||s.until<Date.now()||s.host!==host)fail(401,'Phiên đã hết hạn. Hãy đăng nhập lại.','unauthenticated');
  const u=s.user;
  throttle('requests'+u.uid,240);
  if(route==='avatar'||route.startsWith('upload/')||route.startsWith('file/'))return binary(req,res,u,route,url.searchParams);
  if(req.method!=='POST')fail();
  if(route==='session')return send(res,publicUser(u));
  if(!['workspace','assistant'].includes(route))fail(404);
  const data=await input(req);
  if(data.teamId!=null&&data.teamId!==teamId)fail();
  data.teamId=teamId;
  if(route==='assistant'){
   if(data.mode!=='capabilities'){
    throttle('ai'+u.uid,8);
    const mode=await call(u,{mode:'capabilities'},route);
    if(!mode.localDemo||mode.engine==='openai')fail();
   }
   return send(res,await call(u,data,route));
  }
  const action=data.action;
  if(!allowed.has(action))fail();
  if(action==='markNotifications'){
   const h=onlyTeam(await call(u,{action:'home'}));
   const visible=h.notifications.filter(m=>!m.read);
   if(data.notificationId&&!h.notifications.some(n=>n.id===data.notificationId))fail();
   if(data.all){
    for(const n of visible)await call(u,{action,notificationId:n.id});
    delete data.notificationId;
   }
   data.reminders=Array.isArray(data.reminders)?data.reminders.filter(x=>typeof x==='string'&&h.tasks.some(t=>x.includes(t.id))):[];
   data.all=false;
   if(!data.notificationId&&!data.reminders.length)return send(res,{});
  }
  if(action==='profile'&&data.avatarUrl){
   const url=new URL(data.avatarUrl,'http://no-host');
   const key=decodeURIComponent(url.pathname.split('/').at(-1));
   if(url.origin!=='http://10.0.2.2:9199'||!validAvatar(key)||key.split('/')[1]!==u.uid)fail();
  }
  const v=await call(u,data);
  if(action==='team')v.invitations=[];
  if(action==='home')onlyTeam(v);
  send(res,v);
 }
 const server=http.createServer((req,res)=>handler(req,res).catch(e=>{
   if(res.headersSent)return res.destroy();
   if(e.status&&e.code)send(res,{code:e.code,message:e.message},e.status);
   else send(res,{code:'unavailable',message:'Máy chủ nhóm đang gián đoạn. Vui lòng thử lại.'},503);
 }));
 server.requestTimeout=90000;
 server.headersTimeout=12000;
 server.maxConnections=80;
 return {server,port,verify,rotate,
  codes:()=>users.map(({name,code})=>({name,code})),
  setHost(host){if(qa||!/^[a-z0-9-]+\.trycloudflare\.com$/.test(host))throw Error('Đường dẫn không hợp lệ.');publicHost=host;},
  listen:()=>new Promise((resolve,reject)=>{server.once('error',reject);server.listen(port,loop,resolve);}),
 };
}
module.exports={createGateway};
