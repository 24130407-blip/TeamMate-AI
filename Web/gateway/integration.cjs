'use strict';
// Only the isolated emulators are used for writes.
const assert=require('node:assert/strict');
const {createGateway}=require('./server.cjs');
const g=createGateway(true);
const url='http://127.0.0.1:'+g.port;
const cookies=[];
async function request(i,p,obj={},expected=200){
 const binary=Buffer.isBuffer(obj);
 const r=await fetch(url+'/api/'+p,{method:obj===null?'GET':'POST',headers:{'X-TeamMate-Client':'web',Origin:url,Cookie:cookies[i]||'','Content-Type':binary?'application/octet-stream':'application/json'},body:obj===null?undefined:binary?obj:JSON.stringify(obj)});
 if(r.status!==expected)throw Error(p+' '+(obj?.action||'')+' '+r.status+' expected '+expected+' '+(await r.text()).slice(0,130));
 if(p==='login'&&r.status===200)cookies[i]=r.headers.get('set-cookie').split(';')[0];
 return obj===null?Buffer.from(await r.arrayBuffer()):r.json();
}
const call=(i,action,fields={},status=200)=>request(i,'workspace',{action,...fields},status);
(async()=>{
 console.log(await g.verify());await g.listen();
 try{
 await call(0,'home',{},401);await request(0,'login',{code:'invalid'},401);
 for(const [i,u] of g.codes().entries()){
  const me=await request(i,'login',{code:u.code});assert.equal(me.name,u.name);
  const h=await call(i,'home');assert.equal(h.teams.length,1);
  assert.equal(h.tasks.length,i?5:20);assert.equal(h.summary.percent,80);
  if(i)assert(h.tasks.every(t=>t.assigneeId===me.uid));
 }
 await call(0,'createTeam',{},403);await call(1,'team',{teamId:'unrelated'},403);
 console.log('PASS: roles, isolation, 4 logins, 80%');
 const text='Chào từ điện thoại';
 const msg=await call(1,'sendGroupMessage',{text,clientId:'mobile-test-001'});
 assert((await call(3,'groupMessages')).messages.some(m=>m.id===msg.id&&m.text===text));
 const bytes=Buffer.from('Đồng bộ tài liệu qua Internet.');
 const uploadId='upload-mobile-linh-02';
 await request(1,'upload/'+uploadId,bytes);
 const f=await call(1,'publishAttachment',{uploadId,use:'chat',name:'Tep.txt'});
 assert.deepEqual(await request(2,'file/'+f.id,null),bytes);
 console.log('PASS: group chat, authenticated upload, publish and download');
 const t=(await call(1,'home')).tasks.find(t=>t.status!=='done');
 const scope={taskId:t.id,projectId:t.projectId};
 const rep=await call(1,'submitReport',{...scope,clientId:'mobile-test-report',result:'Đã kiểm thử đồng bộ.'});
 assert((await call(0,'groupMessages')).messages.some(m=>m.id===rep.messageId));
 const decision={...scope,decision:'approve',reportId:rep.id};
 await call(3,'decideReport',decision,403);
 await call(0,'decideReport',decision);
 assert.equal((await call(1,'home')).summary.percent,100);
 assert.equal((await call(0,'home')).summary.percent,85);
 console.log('PASS: submit, role check, approval and sync');
 g.rotate(3);await call(3,'home',{},401);await request(1,'logout');await call(1,'home',{},401);
 console.log('PASS: revocation and logout');
 const a=await request(0,'assistant',{mode:'ask',question:'Nhóm hoàn thành được bao nhiêu công việc?'});
 assert.match(a.content,/17|85/);
 const reply=await request(0,'assistant',{mode:'ask',source:'group_chat',consent:true,question:'Tóm tắt cuộc trò chuyện của nhóm.'});
 assert.equal(reply.engine,'qwen3');assert(reply.content.includes('Tóm tắt'));
 console.log('PASS: Qwen3 answered');
 }finally{g.server.close();}
})().catch(e=>{console.error('FAIL',e.message);process.exitCode=1;});
