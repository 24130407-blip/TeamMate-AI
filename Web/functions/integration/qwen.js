'use strict';
// Deliberately fixed to the isolated demo ports, never the presentation database.
const {accountPassword}=require('../../../tools/accounts.cjs');
const assert = require('node:assert/strict');
const auth = 'http://127.0.0.1:19099/identitytoolkit.googleapis.com/v1/accounts:';
const workspace = 'http://127.0.0.1:15001/demo-teammate/us-central1/workspace';
const roster = [
  { name: 'Bảo', email: 'bao@teammate.test', password: accountPassword('bao') },
  { name: 'Linh', email: 'linh@teammate.test', password: accountPassword('linh') },
  { name: 'Hiệp', email: 'hiep@teammate.test', password: accountPassword('hiep') },
  { name: 'Uyên', email: 'uyen@teammate.test', password: accountPassword('uyen') },
];
const teamName = 'Nhóm phát triển TeamMate AI';
const projectName = 'Phát triển ứng dụng TeamMate AI';

async function post(url, payload, token) {
  const headers = { 'Content-Type': 'application/json' };
  if (token) headers.Authorization = 'Bearer ' + token;
  const response = await fetch(url, {
    method: 'POST', headers, body: JSON.stringify(payload),
    signal: AbortSignal.timeout(50000),
  });
  return response.json();
}

async function call(user, action, data = {}) {
  const res = await post(workspace, { data: { action, ...data } }, user.idToken);
  if (res.error) throw new Error(action + ': ' + res.error.status + ' ' + res.error.message);
  return res.result;
}


(async()=>{
  const assistant=workspace.replace('/workspace','/assistant');
  async function login(index) {
    const user=await post(auth+'signInWithPassword?key=demo-key',{...roster[index],returnSecureToken:true});
    assert.ok(user.idToken);
    return user;
  }
  const me=await login(0), member=await login(3);
  const home=await call(me,'home');
  const team=home.teams.find(x=>x.name===teamName);
  const project=home.projects.find(t=>t.teamId===team.id&&t.name===projectName);
  const teamId=team.id, projectId=project.id;
  async function ask(data, user=me) {
    const response=await post(assistant,{data:{teamId,...data}},user.idToken);
    if(response.error)throw Error(response.error.status+' '+response.error.message);
    const result=response.result;
    console.log(data.mode||'ask',result.engine,result.content?.slice(-410));
    assert.equal(result.engine,'qwen3');
    return result;
  }
  const health=await ask({mode:'capabilities'});
  assert.equal(health.localDemo,true);
  assert.ok(['4B','1.7B'].includes(health.size));
  console.log('PASS: Qwen3 '+health.size+' trên máy.');
  await call(member,'presence',{teamId,typing:true});
  let live=await call(me,'presence',{teamId});
  assert.ok(live.people.some(m=>m.id===member.localId&&m.online&&m.typing));
  await call(member,'preferences',{teamId,markRead:true,until:Date.now()});
  await call(member,'presence',{teamId,leave:true});
  live=await call(me,'presence',{teamId});
  assert.ok(live.people.some(m=>m.id===member.localId&&!m.online&&!m.typing&&m.readAt>0));
  console.log('PASS: trạng thái trong phòng, đang nhập, đã đọc và rời phòng.');
  const pending=home.tasks.find(t=>t.projectId===projectId&&t.pendingReportId);
  assert.ok(pending);
  const review={mode:'reviewReport',projectId,taskId:pending.id,reportId:pending.pendingReportId};
  await assert.rejects(()=>ask(review,member),/PERMISSION_DENIED/);
  const reviewed=await ask(review);
  assert.ok(reviewed.content.length>20);
  const item=await call(me,'task',{teamId,projectId,taskId:pending.id});
  assert.equal(item.pendingReportId,pending.pendingReportId);
  const fileId=item.taskReports[0].attachments[0].id;
  await assert.rejects(()=>ask({mode:'document',fileId},member),/PERMISSION_DENIED/);
  assert.ok((await ask({mode:'document',fileId})).content.length>8);
  await assert.rejects(()=>ask({mode:'risk',projectId},member),/PERMISSION_DENIED/);
  assert.ok((await ask({mode:'risk',projectId})).content.length>10);
  console.log('PASS: rà soát không tự duyệt, đọc minh chứng, phân tích rủi ro, từ chối truy cập trái quyền.');
  const progress=await ask({question:'Nhóm mình đang làm tới đâu rồi?'});
  assert.match(progress.content,/80% \(16\/20/);
  assert.match(progress.content,/Gợi ý của Qwen3/);
  const personal=await ask({question:'Nhóm mình đang làm tới đâu rồi?'},member);
  assert.match(personal.content,/4\/5/);
  assert.doesNotMatch(personal.content,/16\/20|Hiệp|Linh|Bảo/);
  await assert.rejects(()=>ask({mode:'plan',projectId,question:'Chia việc'},member),/PERMISSION_DENIED/);
  console.log('PASS: Qwen3 thật, Bảo thấy 16/20, Uyên chỉ thấy 4/5, chặn thành viên tạo đề xuất.');
  const chat=await ask({source:'group_chat',consent:true,question:'Tóm tắt trò chuyện gần đây.',inRoom:true});
  assert.match(chat.content,/Tóm tắt trò chuyện/);
  const room=await call(me,'groupMessages',{teamId});
  assert.ok(room.messages.some(m=>m.kind==='ai'&&m.engine==='qwen3'));
  const other=await call(member,'groupMessages',{teamId});
  assert.ok(!other.messages.some(m=>m.kind==='ai'&&m.text===chat.content));
  const old=room.messages.find(m=>m.fileName==='Kich-ban-demo.txt');
  assert.ok(old);
  assert.ok((await ask({mode:'document',legacy:true,fileId:old.id},member)).content.length>6);
  const {pdf,docx}=require('./samples');
  const samples={'read.pdf':pdf(),'read.docx':docx()};
  for(const [name,bytes] of Object.entries(samples)){
    const uploadId='qwen_doc_'+name.replace('.','_');
    const path=encodeURIComponent('incoming/'+member.localId+'/'+uploadId);
    const response=await fetch('http://127.0.0.1:19199/v0/b/demo-teammate.appspot.com/o?name='+path,{method:'POST',headers:{Authorization:'Firebase '+member.idToken,
      'Content-Type':'application/octet-stream','X-Goog-Upload-Protocol':'raw'},body:bytes});
    assert.ok(response.ok);
    const doc=await call(member,'publishAttachment',{teamId,uploadId,name,use:'chat'});
    const result=await ask({mode:'document',fileId:doc.id},member);
    assert.match(result.content,/TeamMate/i);
  }
  console.log('PASS: Qwen3 đọc tệp chat cũ, PDF và Word từ Storage theo quyền.');
  const creative=await ask({question:'Gợi ý lời mở đầu thuyết trình.'});
  assert.ok(creative.content.length>15);
  assert.doesNotMatch(creative.content,/Gợi ý của Qwen3|16\/20/);
  assert.match(chat.content,/Thông báo trong khoảng đã chọn/);
  console.log('PASS: Qwen3 tóm tắt riêng trong chat nhóm và trả lời câu hỏi mở.');
  for(const [mode,question] of [['plan','Hiệp làm giao diện Kanban, Uyên hoàn thành đăng nhập và Linh làm báo cáo.'],['assign','Đề xuất người phụ trách cho các việc còn mở.']]){
    const result=await ask({projectId,mode,question});
    assert.ok(result.suggestionId);
    const detail=await call(me,'project',{teamId,projectId});
    const draft=detail.suggestions.find(s=>s.id===result.suggestionId);
    assert.equal(draft.status,'pending');
    assert.ok(draft.tasks.length>0);
    assert.equal(detail.tasks.length,20);
    assert.equal(detail.summary.percent,80);
  }
  const report=await ask({mode:'report',projectId,question:'Báo cáo tuần này'});
  assert.match(report.content,/16\/20/);
  const detail=await call(me,'project',{teamId,projectId});
  assert.ok(detail.reports.some(r=>r.content===report.content&&!r.shared));
  console.log('PASS: Qwen3 lập đề xuất, phân công chờ duyệt, báo cáo tuần riêng và bảo toàn tiến độ.');
})().catch(error=>{console.error(error);process.exitCode=1;});
