'use strict';
const qwen=require('./qwen');
const {extract}=require('./reader');
module.exports=({db,scope,read,list,projectScope,projectAccess,access,chatBucket,files,id,fail,deny,now})=>async(input,uid)=>{
  const mode=input.mode,team=scope(input.teamId);
  async function get(tx){
    if(mode==='document'){
      if(input.legacy===true){
        await access(tx,team,uid);
        const message=await read(tx,team.messages.doc(id(input.fileId)));
        if(message.kind!=='file'||message.fileId||message.deletedAt||message.projectId||message.privateUid)deny();
        const ext=message.fileName.split('.').at(-1).toLowerCase();
        if(!['docx','pdf','txt','csv'].includes(ext))fail('invalid-argument','Không hỗ trợ loại tệp này.');
        return {ext,path:'group-chat/'+team.team.id+'/'+message.id};
      }
      const file=await read(tx,team.team.collection('attachments').doc(id(input.fileId)));
      await files.check(tx,team,uid,file);
      if(file.use==='chat'){
        const message=await read(tx,team.messages.doc(file.id));
        if(message.deletedAt||message.fileId!==file.id)deny();
      }
      const ext=file.fileName.split('.').at(-1).toLowerCase();
      if(!['docx','pdf','txt','csv'].includes(ext)||file.bytes>20*1024*1024)fail('invalid-argument','Chọn PDF, DOCX, TXT hoặc CSV tối đa 20 MB.');
      return {ext,path:file.storagePath};
    }
    const refs=projectScope(team,input.projectId);
    const {leader,project}=await projectAccess(tx,team,refs,uid);
    if(!leader)deny();
    if(mode==='reviewReport'){
      const ref=refs.tasks.doc(id(input.taskId));
      const task=await read(tx,ref);
      const report=await read(tx,ref.collection('task_reports').doc(id(input.reportId)));
      if(task.pendingReportId!==report.id||report.status!=='review')fail('failed-precondition','Báo cáo không còn chờ duyệt.');
      return {title:qwen.clean(task.title),goal:qwen.clean(task.description,850),result:qwen.clean(report.result,2000),
        remaining:qwen.clean(report.remaining,750),obstacles:qwen.clean(report.obstacles,750),
        attachments:report.attachments?.length||0};
    }
    const tasks=await list(tx,refs.tasks);
    const open=tasks.filter(t=>t.status!=='done').sort((a,b)=>a.deadline-b.deadline);
    const people=await Promise.all(project.memberIds.slice(0,32).map(async p=>{
      const user=await tx.get(db.collection('users').doc(p));
      return {name:qwen.clean(user.get('fullName'),50),open:open.filter(t=>t.assigneeId===p).length};
    }));
    const current=now();
    const risks=await Promise.all(open.filter(t=>t.deadline-current<7*86400000||current-t.updatedAt>3*86400000).slice(0,10).map(async t=>{
      const reports=await list(tx,refs.tasks.doc(t.id).collection('task_reports').orderBy('createdAt','desc').limit(1));
      return {task:qwen.clean(t.title),owner:people[project.memberIds.indexOf(t.assigneeId)]?.name||'Chưa xác định',
        state:t.status,late:current>t.deadline,stalled:current-t.updatedAt>3*86400000,
        obstacle:qwen.clean(reports[0]?.obstacles,160)};
    }));
    return {people,risks};
  }
  const inputData=await db.runTransaction(async tx=>{
    const value=await get(tx);
    const limit=db.collection('users').doc(uid).collection('limits').doc('assistant');
    const prev=(await tx.get(limit)).data();
    const active=prev&&now()-prev.start<60000;
    if(active&&prev.count>=12)fail('resource-exhausted','Vui lòng chờ một phút trước khi thử lại.');
    tx.set(limit,{start:active?prev.start:now(),count:active?prev.count+1:1});
    return value;
  });
  if(mode==='risk'&&!inputData.risks.length)return {engine:'local',content:'Không có việc trễ hạn, sắp đến hạn trong 7 ngày hoặc lâu chưa cập nhật.'};
  const client=await qwen.connect();
  if(!client)fail('unavailable','Chưa kết nối Qwen3.');
  let payload=inputData;
  if(mode==='document'){
    const [bytes]=await chatBucket().file(inputData.path).download();
    const text=await extract(bytes,inputData.ext).catch(err=>{console.warn('Reader error',err.code||err.name);return '';});
    if(!text.trim())fail('failed-precondition','Không trích được văn bản. Hãy dùng tệp có chữ, không khóa mật khẩu.');
    payload={text:qwen.clean(text,6400)};
  }
  const content=await qwen.inspect(mode,payload,client).catch(e=>{console.warn('Local analysis failed',mode,e.message.slice(0,60));fail('failed-precondition','Qwen3 chưa trả lời trọn vẹn. Hãy thử lại.');});
  // A revoked document or an already decided report cannot be returned after inference.
  const latest=await db.runTransaction(get);
  if(JSON.stringify(latest)!==JSON.stringify(inputData))fail('aborted','Dữ liệu vừa thay đổi. Hãy phân tích lại.');
  return {engine:'qwen3',size:client.size,content};
};
