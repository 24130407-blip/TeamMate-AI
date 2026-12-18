// Shared domain operations. All reads are complete before transaction writes.
module.exports = ({ db, id, now, deny, fail, read, list, required, optional, access, scope,
  chatAuthor, taskAccess, activity, projectAccess, projectScope, FieldValue, hash }) => {
  const signal = (tx, team) => tx.set(team.team.collection('live').doc('changes'),
    { revision: FieldValue.increment(1), updatedAt: now() }, { merge:true });
  const notice = (tx, uid, team, title, fields = {}) => {
    if (!uid) return;
    const inbox = db.collection('users').doc(uid);
    tx.create(inbox.collection('notifications').doc(), { title, teamId: team.team.id, ...fields, createdAt: now(), read: false });
    tx.set(inbox.collection('live').doc('changes'), {revision: FieldValue.increment(1)}, {merge:true});
  };
  const actions = {
    async transferLeader(tx, input, uid, team, leader) {
      if (!leader || uid === input.userId) deny();
      const target = team.members.doc(id(input.userId));
      await read(tx, target);
      const name = await chatAuthor(tx, target.id);
      tx.update(team.members.doc(uid), {role:'member'});
      tx.update(target, {role:'leader'});
      tx.update(team.team, {ownerId:target.id, updatedAt:now()});
      tx.create(team.messages.doc(), {kind:'system',text:name+' đã nhận quyền trưởng nhóm.',createdAt:now()});
      notice(tx,target.id,team,'Bạn đã được chuyển quyền trưởng nhóm.');
      return {};
    },
    async preferences(tx, input, uid, team) {
      const prefs = {};
      for (const key of ['pinned','muted']) if (typeof input[key]==='boolean') prefs[key]=input[key];
      if (input.markRead === true) {
        const member=await read(tx,team.members.doc(uid));
        prefs.readAt=Math.max(member.readAt||0,Number.isSafeInteger(input.until)?Math.min(now(),input.until):now());
      }
      if (Object.keys(prefs).length) {
        tx.update(team.members.doc(uid),prefs);
        tx.set(db.collection('users').doc(uid).collection('live').doc('changes'),{revision:FieldValue.increment(1)},{merge:true});
      }
      return {};
    },
    async messageAction(tx, input, uid, team, leader) {
      const ref = team.messages.doc(id(input.messageId));
      const message = await read(tx,ref);
      if (message.deletedAt || message.privateUid && message.privateUid!==uid) deny();
      if (message.projectId) {
        const p = projectScope(team,message.projectId);
        await projectAccess(tx,team,p,uid);
        if(message.taskId) taskAccess(await read(tx,p.tasks.doc(message.taskId)),leader,uid);
      }
      const change = {updatedAt:now()};
      if (input.operation === 'pin') {
        if (!leader || message.privateUid) deny();
        change.pinned = !message.pinned;
      } else if (input.operation === 'react') {
        const reactions = {...message.reactions};
        if (!['👍','❤️','🎉','😂','😮','🙏'].includes(input.emoji)) fail('invalid-argument','Cảm xúc không hợp lệ.');
        if (reactions[uid]===input.emoji) delete reactions[uid]; else reactions[uid]=input.emoji;
        change.reactions = reactions;
      } else {
        if(message.authorId!==uid || !['text','file','image'].includes(message.kind) || message.taskId) deny();
        if(input.operation==='edit') {
          if(message.kind!=='text') deny();
          change.text=required(input.text,3000);
          change.editedAt=now();
        } else if(input.operation==='delete') {
          tx.set(ref,{kind:'system',text:'Tin nhắn đã được thu hồi',deletedAt:now(),createdAt:message.createdAt});
          return {};
        } else deny();
      }
      tx.update(ref,change);
      return {};
    },
    async sendGroupMessage(tx,input,uid,team) {
      const text=required(input.text,3000);
      const author=await chatAuthor(tx,uid);
      const ref=input.clientId ? team.messages.doc(hash(uid+'/'+id(input.clientId))) : team.messages.doc();
      if ((await tx.get(ref)).exists) return {id:ref.id};
      let replyTo = null;
      if (input.replyTo) {
        const reply=await read(tx,team.messages.doc(id(input.replyTo)));
        if (reply.projectId || reply.privateUid || reply.deletedAt) deny();
        replyTo=reply.id;
      }
      const mentions = Array.isArray(input.mentions) ? [...new Set(input.mentions.map(id))].slice(0,12) : [];
      for (const person of mentions) {
        await read(tx,team.members.doc(person));
        if (!text.includes('@'+await chatAuthor(tx,person))) deny();
      }
      tx.create(ref,{kind:'text',authorId:uid,author,text,replyTo,mentions,createdAt:now()});
      for(const person of mentions) if(person!==uid) notice(tx,person,team,author+' đã nhắc đến bạn.',{messageId:ref.id});
      return {id:ref.id};
    },
  };
  const projectActions = {
    async checklist(tx,input,uid,team,refs,{leader}) {
      const taskRef=refs.tasks.doc(id(input.taskId));
      const task=await read(tx,taskRef);
      taskAccess(task,leader,uid);
      const items=[...(task.checklist || [])];
      if(input.itemId) {
        const item=items.find(row=>row.id===input.itemId);
        if(!item) fail('not-found','Không tìm thấy mục này.');
        item.done=input.done===true;
      } else {
        if(items.length>=60) fail('resource-exhausted','Đã đủ 60 mục.');
        items.push({id:refs.tasks.doc().id,title:required(input.title),done:false});
      }
      tx.update(taskRef,{checklist:items,updatedAt:now()});
      activity(tx,refs,uid,task.id,'checklist');
      return {};
    },
    async submitReport(tx,input,uid,team,refs,{leader,project}) {
      const taskRef=refs.tasks.doc(id(input.taskId));
      const task=await read(tx,taskRef);
      taskAccess(task,leader,uid);
      if (task.assigneeId!==uid) deny();
      const reportId=hash(uid+'/'+task.id+'/'+id(input.clientId));
      const ref=taskRef.collection('task_reports').doc(reportId);
      const existing=await tx.get(ref);
      if(existing.exists) return {id:ref.id, messageId:existing.get('messageId')};
      if(task.pendingReportId || task.status==='done') fail('failed-precondition','Nhiệm vụ đã hoàn thành hoặc đang có báo cáo chờ duyệt.');
      const author=await chatAuthor(tx,uid);
      const owner=(await read(tx,team.team)).ownerId;
      const message=team.messages.doc();
      const files=Array.isArray(input.files)?[...new Set(input.files.map(id))]:[];
      if(files.length>4) fail('invalid-argument','Mỗi báo cáo tối đa 4 tệp.');
      const attachments=[];
      for(const fileId of files) {
        const file=await read(tx,team.team.collection('attachments').doc(fileId));
        if(file.authorId!==uid || file.taskId!==task.id || file.projectId!==project.id || file.reportId || file.use!=='report') deny();
        attachments.push({id:file.id,fileName:file.fileName,bytes:file.bytes,mime:file.mime});
      }
      const link=optional(input.link,1200);
      if(link && !/^https?:\/\/[^\s]+$/i.test(link)) fail('invalid-argument','Đường dẫn cần bắt đầu bằng https:// hoặc http://.');
      const report={result:required(input.result,3000),remaining:optional(input.remaining,1500),
        obstacles:optional(input.obstacles,1500),link,attachments,authorId:uid,author,
        taskTitle:task.title,taskId:task.id,projectId:project.id,projectName:project.name,
        reportId:ref.id,status:'review',createdAt:now(),messageId:message.id};
      tx.create(ref,report);
      tx.create(message,{...report,kind:'task_report',assignee:author});
      for (const file of attachments) tx.update(team.team.collection('attachments').doc(file.id),{reportId:ref.id});
      tx.update(taskRef,{status:'review',pendingReportId:ref.id,updatedAt:now()});
      activity(tx,refs,uid,task.id,'report',{oldStatus:task.status,newStatus:'review',reportId:ref.id});
      notice(tx,owner,team,author+' đã gửi báo cáo nhiệm vụ.',{messageId:message.id,projectId:project.id,taskId:task.id});
      return {id:ref.id,messageId:message.id};
    },
    async decideReport(tx,input,uid,team,refs,{leader,project}) {
      if(!leader) deny();
      const taskRef=refs.tasks.doc(id(input.taskId));
      const task=await read(tx,taskRef);
      const reportRef=taskRef.collection('task_reports').doc(id(input.reportId));
      const report=await read(tx,reportRef);
      const approved=input.decision==='approve';
      if(!approved && input.decision!=='revise') deny();
      const state=approved?'done':'revision';
      if(report.status===state) return {status:state};
      if(report.status!=='review'||task.pendingReportId!==report.id || task.status!=='review')
        fail('failed-precondition','Báo cáo này đã được xử lý.');
      const author=await chatAuthor(tx,uid);
      const when=now();
      const status=approved?'done':'progress';
      const reason=approved?'':required(input.reason,1500);
      const changes={status:state,reviewedBy:uid,reviewer:author,reason,reviewedAt:when,updatedAt:when};
      tx.update(reportRef,changes);
      tx.update(team.messages.doc(report.messageId),changes);
      tx.update(taskRef,{status,pendingReportId:FieldValue.delete(),updatedAt:when,
        completedAt:approved?when:FieldValue.delete()});
      if(approved) tx.create(team.messages.doc(),{kind:'completion',author,authorId:uid,assignee:report.author,
        taskTitle:task.title,projectName:project.name,taskId:task.id,projectId:project.id,createdAt:when+1});
      activity(tx,refs,uid,task.id,'status',{oldStatus:'review',newStatus:status,note:reason,reportId:report.id});
      notice(tx,report.authorId,team,approved?'Báo cáo đã được duyệt.':'Báo cáo cần chỉnh sửa.',
        {messageId:report.messageId,projectId:project.id,taskId:task.id});
      return {status:state};
    },
  };
  return {signal,notice,actions,projectActions};
};