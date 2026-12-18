const assert = require('node:assert/strict');

const project = 'demo-teammate';
const functions = 'http://' + (process.env.TEAMMATE_FUNCTIONS_HOST || '127.0.0.1:5001') +
  '/' + project + '/us-central1/';
const auth = 'http://' + (process.env.FIREBASE_AUTH_EMULATOR_HOST || '127.0.0.1:9099') +
  '/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo-key';
const stamp = Date.now();
const startDate = stamp - 86400000;
const deadline = stamp + 86400000;

async function post(url, body, token) {
  const headers = { 'Content-Type': 'application/json' };
  if (token) headers.Authorization = 'Bearer ' + token;
  const response = await fetch(url, { method: 'POST', headers, body: JSON.stringify(body) });
  return response.json();
}

const run = (user, action, fields = {}) =>
  post(functions + 'workspace', { data: { action, ...fields } }, user?.idToken);
async function ok(user, action, fields) {
  const response = await run(user, action, fields);
  assert.ok(response.result, JSON.stringify(response));
  return response.result;
}

async function signUp(name) {
  const result = await post(auth, {
    email: name + stamp + '@example.test',
    password: require('node:crypto').randomBytes(20).toString('hex'),
    returnSecureToken: true
  });
  assert.ok(result.idToken, JSON.stringify(result));
  await ok(result, 'profile', { fullName: name });
  return result;
}

async function main() {
  const leader = await signUp('leader');
  const member = await signUp('member');
  const outsider = await signUp('outsider');
  const team = await ok(leader, 'createTeam', { name: 'Team smoke' });
  const teamId = team.id;
  const { code } = await ok(leader, 'invite', { teamId });
  await ok(member, 'join', { code });
  const reply = await ok(member, 'sendGroupMessage', { teamId, text: 'Đã gửi bản nháp' });
  assert.equal((await ok(leader, 'groupMessages', { teamId })).messages[0].text, 'Đã gửi bản nháp');
  assert.equal((await run(outsider, 'groupMessages', { teamId })).error.status, 'PERMISSION_DENIED');
  assert.equal((await run(outsider, 'sendGroupMessage', { teamId, text: 'Không có quyền' })).error.status,
    'PERMISSION_DENIED');
  const bytes = Buffer.from('TeamMate file test').toString('base64');
  const attachment = await ok(leader, 'uploadChatFile', { teamId, name: 'ban-nhap.txt', bytes });
  const newMessages = await ok(member, 'groupMessages', { teamId, after: reply.id });
  assert.deepEqual(newMessages.messages.map(message => message.id), [attachment.id]);
  const fileFields = { teamId, messageId: attachment.id };
  assert.deepEqual(await ok(member, 'downloadChatFile', fileFields), { name: 'ban-nhap.txt', bytes });
  assert.equal((await run(outsider, 'downloadChatFile', fileFields)).error.status, 'PERMISSION_DENIED');
  assert.equal((await run(outsider, 'uploadChatFile', {teamId, name:'test.txt', bytes})).error.status,
    'PERMISSION_DENIED');
  assert.equal((await run(member, 'uploadChatFile', {teamId, name:'empty.txt', bytes:''})).error.status,
    'INVALID_ARGUMENT');
  const secondMember=await signUp('linh');
  const thirdMember=await signUp('uyen');
  await ok(secondMember,'join',{code});
  const personalInvite=await ok(leader,'invite',{teamId,email:thirdMember.email});
  assert.equal((await ok(thirdMember,'home')).notifications[0].inviteCode,personalInvite.code);
  assert.equal((await run(outsider,'join',{code:personalInvite.code})).error.status,'PERMISSION_DENIED');
  await ok(thirdMember,'join',{code:personalInvite.code});
  assert.equal((await ok(thirdMember,'home')).notifications.some(n=>n.inviteCode===personalInvite.code),false);
  assert.ok((await ok(leader,'documents',{teamId})).documents.some(d=>d.id===attachment.id));
  console.log('PASS: lời mời đích danh trong ứng dụng và tệp phiên bản cũ.');
  assert.equal((await ok(leader,'team',{teamId})).members.length,4);
  const projectRecord = await ok(leader, 'saveProject', { teamId, name: 'Dự án kiểm thử',
    startDate, deadline, status: 'active', memberIds: [member.localId,secondMember.localId,thirdMember.localId] });
  const scope = { teamId, projectId: projectRecord.id };
  const forbidden = await run(outsider, 'project', scope);
  assert.equal(forbidden.error.status, 'PERMISSION_DENIED');
  if (process.env.TEAMMATE_TEST_EMPTY_AI === '1') {
    const assistant = (user, mode) => post(functions + 'assistant', {
      data: { ...scope, mode, question: 'Tiến độ của dự án?' }
    }, user.idToken);
    const answer = await assistant(member, 'ask');
    assert.match(answer.result.content, /Chưa có dữ liệu/);
    const chat = await ok(member, 'chat', { ...scope, conversationId: answer.result.conversationId });
    assert.equal(chat.messages.length, 2);
    const teamAnswer = await post(functions + 'assistant', {
      data: { teamId, question: 'Nhóm mình đang làm tới đâu?' }
    }, member.idToken);
    const teamChat = await ok(member, 'teamChat', { teamId, conversationId: teamAnswer.result.conversationId });
    assert.equal(teamChat.messages.length, 2);
    assert.equal((await assistant(member, 'report')).error.status, 'PERMISSION_DENIED');
    assert.ok((await assistant(leader, 'report')).result);
    const reports = (await ok(leader, 'project', scope)).reports;
    assert.equal(reports.length, 1);
    assert.equal((await ok(member, 'project', scope)).reports.length, 0);
    await ok(leader, 'shareReport', { ...scope, reportId: reports[0].id, shared: true });
    assert.equal((await ok(member, 'project', scope)).reports.length, 1);
    console.log('PASS: AI khi dự án chưa có nhiệm vụ, hội thoại và quyền báo cáo.');
  }
  const task = await ok(leader, 'saveTask', { ...scope, title: 'Nhiệm vụ của member',
    priority: 'high', startDate, deadline, assigneeId: member.localId });
  await ok(leader, 'saveTask', { ...scope, title: 'Nhiệm vụ của leader',
    priority: 'medium', startDate, deadline, assigneeId: leader.localId });
  const taskScope = { ...scope, taskId: task.id };
  assert.equal((await ok(member, 'project', scope)).tasks.length, 1);
  assert.equal((await ok(member, 'team', { teamId })).tasks.length, 1);
  assert.equal((await ok(leader, 'team', { teamId })).tasks.length, 2);
  assert.equal((await ok(leader, 'home')).summary.total, 2);
  await ok(member, 'comment', { ...taskScope, kind: 'progress', content: 'Tôi đã làm xong' });
  assert.equal((await ok(member, 'project', scope)).summary.counts.done, 0);
  const deniedMove = await run(member, 'move', { ...taskScope, status: 'done' });
  assert.equal(deniedMove.error.status, 'PERMISSION_DENIED');
  await ok(member, 'move', { ...taskScope, status: 'progress' });
  await ok(member, 'move', { ...taskScope, status: 'review' });
  assert.equal((await ok(member, 'project', scope)).summary.counts.done, 0);
  await ok(leader, 'move', { ...taskScope, status: 'done' });
  await ok(leader, 'move', { ...taskScope, status: 'done' });
  const statusMessages = (await ok(member, 'groupMessages', { teamId })).messages
    .filter(message => message.taskId === task.id);
  assert.deepEqual(statusMessages.map(message => message.kind), ['completion', 'review']);
  assert.equal(statusMessages[0].projectName, 'Dự án kiểm thử');
  assert.equal(statusMessages[0].assignee, 'member');
  assert.equal(statusMessages[0].author, 'leader');
  assert.equal(statusMessages[1].author, 'member');
  if (process.env.TEAMMATE_TEST_EMPTY_AI === '1') {
    const digest = await post(functions + 'assistant', {
      data: { teamId, source: 'group_chat', consent:true, question: 'Tóm tắt trò chuyện gần đây.' }
    }, member.idToken);
    assert.equal(digest.result.engine, 'local');
    assert.match(digest.result.content, /Đã gửi bản nháp/);
    assert.match(digest.result.content, /Đã hoàn thành: Nhiệm vụ của member/);
    if (/^127\.0\.0\.1:\d+$/.test(process.env.FIRESTORE_EMULATOR_HOST || '')) {
      await checkModelContract(member, teamId, task.id);
    }
  }
  console.log('PASS: trò chuyện nhóm, tệp đính kèm, phân quyền, cập nhật nhiệm vụ và bản tóm tắt.');
  const revisionTask=await ok(leader,'saveTask',{...scope,title:'Báo cáo ứng dụng',priority:'high',startDate,deadline,assigneeId:member.localId});
  const reportScope={...scope,taskId:revisionTask.id};
  const draft={...reportScope,clientId:'first',result:'Đã hoàn tất',obstacles:'Đang kiểm tra'};
  let proofUrl;
  if(process.env.FIREBASE_STORAGE_EMULATOR_HOST) {
    const uploadId='testProof_123456';
    const uri='http://'+process.env.FIREBASE_STORAGE_EMULATOR_HOST+'/v0/b/demo-teammate.appspot.com/o?name='+encodeURIComponent('incoming/'+member.localId+'/'+uploadId);
    const send=user=>fetch(uri,{method:'POST',headers:{Authorization:'Firebase '+user.idToken,'Content-Type':'application/octet-stream','X-Goog-Upload-Protocol':'raw'},body:Buffer.from('proof')});
    assert.equal((await send(outsider)).status,403);
    const upload=await send(member);
    assert.ok(upload.ok,await upload.text());
    const file=await ok(member,'publishAttachment',{...reportScope,uploadId,name:'ket-qua.txt',use:'report'});
    draft.files=[file.id];
    proofUrl=functions+'downloadAttachment?teamId='+teamId+'&fileId='+file.id;
    assert.equal((await fetch(proofUrl,{headers:{Authorization:'Bearer '+leader.idToken}})).status,403);
  }
  const [one,two]=await Promise.all([ok(member,'submitReport',draft),ok(member,'submitReport',draft)]);
  assert.equal(one.id,two.id);
  assert.equal((await run(leader,'removeMember',{teamId,userId:member.localId})).error.status,'FAILED_PRECONDITION');
  assert.equal((await run(secondMember,'chatItem',{teamId,messageId:one.messageId})).error.status,'PERMISSION_DENIED');
  assert.equal((await ok(leader,'chatItem',{teamId,messageId:one.messageId})).message.reportId,one.id);
  if(proofUrl) {
    const get=user=>fetch(proofUrl,{headers:{Authorization:'Bearer '+user.idToken}});
    assert.equal(await (await get(leader)).text(),'proof');
    assert.equal((await get(secondMember)).status,403);
    assert.equal((await ok(leader,'documents',reportScope)).documents.length,1);
    assert.equal((await ok(secondMember,'documents',reportScope)).documents.length,0);
    console.log('PASS: bằng chứng trong báo cáo trước, sau khi gửi và phân quyền tải tệp.');
  }
  assert.equal((await run(leader,'move',{...reportScope,status:'done'})).error.status,'FAILED_PRECONDITION');
  assert.equal((await ok(secondMember,'groupMessages',{teamId})).messages.some(m=>m.reportId===one.id),false);
  const answer={...reportScope,reportId:one.id,decision:'revise',reason:'Thêm ảnh'};
  assert.equal((await run(member,'decideReport',answer)).error.status,'PERMISSION_DENIED');
  await ok(leader,'decideReport',answer);
  assert.equal((await ok(member,'task',reportScope)).status,'progress');
  const corrected=await ok(member,'submitReport',{...draft,files:[],clientId:'second'});
  const approve={...reportScope,reportId:corrected.id,decision:'approve'};
  await Promise.all([ok(leader,'decideReport',approve),ok(leader,'decideReport',approve)]);
  const timeline=(await ok(leader,'groupMessages',{teamId})).messages.filter(m=>m.taskId===revisionTask.id);
  assert.equal(timeline.filter(m=>m.kind==='completion').length,1);
  assert.equal(timeline.filter(m=>m.kind==='task_report').length,2);
  assert.equal((await ok(member,'task',reportScope)).status,'done');
  assert.equal((await ok(leader,'home')).summary.percent,67);
  if (process.env.TEAMMATE_TEST_EMPTY_AI === '1') {
    const response=await post(functions+'assistant',{data:{teamId,inRoom:true,question:'Nhóm mình làm tới đâu rồi?'}},leader.idToken);
    assert.match(response.result.content,/67%/);
    const week=(await ok(leader,'project',scope)).reports[0];
    await ok(leader,'postReport',{...scope,reportId:week.id});
    await ok(leader,'postReport',{...scope,reportId:week.id});
    assert.equal((await ok(member,'groupMessages',{teamId})).messages.filter(m=>m.kind==='weekly').length,1);
  }
  const chatText=await ok(member,'sendGroupMessage',{teamId,text:'Bản thử',clientId:'chat-1'});
  assert.equal((await ok(member,'sendGroupMessage',{teamId,text:'Bản thử',clientId:'chat-1'})).id,chatText.id);
  await ok(member,'messageAction',{teamId,messageId:chatText.id,operation:'edit',text:'Bản sửa'});
  await ok(leader,'messageAction',{teamId,messageId:chatText.id,operation:'react',emoji:'👍'});
  await ok(leader,'messageAction',{teamId,messageId:chatText.id,operation:'pin'});
  assert.equal((await ok(member,'groupMessages',{teamId,pinned:true})).pinned[0].id,chatText.id);
  if(process.env.TEAMMATE_TEST_EMPTY_AI==='1'){
    const status=await post(functions+'assistant',{data:{mode:'capabilities'}},leader.idToken);
    assert.equal(status.result.configured,false);
    const report=await post(functions+'assistant',{data:{...scope,mode:'report',inRoom:true,question:'Tạo báo cáo tuần này.'}},leader.idToken);
    assert.match(report.result.content,/67%/);
    const feed=await ok(leader,'groupMessages',{teamId});
    assert.ok(feed.messages.some(m=>m.kind==='ai'&&m.projectId===scope.projectId));
    assert.ok(!(await ok(member,'groupMessages',{teamId})).messages.some(m=>m.kind==='ai'&&m.projectId===scope.projectId));
    console.log('PASS: lọc tin ghim, cấu hình trợ lý, lưu báo cáo tuần từ chat cho đúng người.');
  }
  assert.equal((await run(leader,'messageAction',{teamId,messageId:chatText.id,operation:'delete'})).error.status,'PERMISSION_DENIED');
  const mark=await ok(leader,'home');
  assert.ok(mark.notifications.length>0);
  await ok(leader,'markNotifications');
  if (process.env.FIREBASE_STORAGE_EMULATOR_HOST) {
    const key='report_upload_01';
    const path=encodeURIComponent('incoming/'+member.localId+'/'+key);
    const upload=await fetch('http://'+process.env.FIREBASE_STORAGE_EMULATOR_HOST+'/v0/b/demo-teammate.appspot.com/o?name='+path,{
      method:'POST',headers:{Authorization:'Firebase '+member.idToken,'Content-Type':'application/octet-stream','X-Goog-Upload-Protocol':'raw'},body:Buffer.from('demo text')});
    assert.equal(upload.ok,true,await upload.text());
    const stored=await ok(member,'publishAttachment',{teamId,uploadId:key,name:'kiem-tra.txt',caption:'Tệp kiểm tra'});
    const url=functions+'downloadAttachment?teamId='+teamId+'&fileId='+stored.id;
    const get=user=>fetch(url,{headers:{Authorization:'Bearer '+user.idToken}});
    assert.equal(await (await get(leader)).text(),'demo text');
    assert.equal((await get(outsider)).status,403);
    await ok(member,'messageAction',{teamId,messageId:stored.id,operation:'delete'});
    assert.equal((await get(leader)).status,403);
    assert.ok(!(await ok(member,'documents',{teamId})).documents.some(m=>m.id===stored.id));
    console.log('PASS: Storage trực tiếp, tải có xác thực, thu hồi và chặn người ngoài.');
    if(process.env.TEAMMATE_LARGE_FILE_TEST==='1'){
      const large=Buffer.alloc(20*1024*1024,97);
      const stage=(uploadId,body)=>fetch('http://'+process.env.FIREBASE_STORAGE_EMULATOR_HOST+
        '/v0/b/demo-teammate.appspot.com/o?name='+encodeURIComponent('incoming/'+member.localId+'/'+uploadId),{
          method:'POST',headers:{Authorization:'Firebase '+member.idToken,'Content-Type':'application/octet-stream','X-Goog-Upload-Protocol':'raw'},body});
      const atLimit=await stage('twentyMB',large);
      assert.ok(atLimit.ok,await atLimit.text());
      const file=await ok(member,'publishAttachment',{teamId,uploadId:'twentyMB',name:'large.txt',use:'chat'});
      const response=await fetch(functions+'downloadAttachment?teamId='+teamId+'&fileId='+file.id,{headers:{Authorization:'Bearer '+leader.idToken}});
      assert.equal(response.status,200);
      assert.ok(Buffer.from(await response.arrayBuffer()).equals(large));
      const tooBig=await stage('overLimit',Buffer.alloc(large.length+1,97));
      assert.equal(tooBig.status,403);
      console.log('PASS: gửi và tải trùng từng byte ở 20 MiB, chặn thêm 1 byte.');
    }
  }
  console.log('PASS: gửi báo cáo đồng thời, yêu cầu sửa, gửi lại, duyệt lặp, tin nhắn và thông báo.');
  const privateQuestion=await post(functions+'assistant',{data:{teamId,inRoom:true,question:'Nhóm mình làm tới đâu rồi?'}},thirdMember.idToken);
  assert.ok(privateQuestion.result.content);
  assert.equal((await ok(leader,'groupMessages',{teamId})).messages.some(m=>m.privateUid===thirdMember.localId),false);
  assert.equal((await ok(thirdMember,'groupMessages',{teamId})).messages.some(m=>m.privateUid===thirdMember.localId),true);
  const permissions = async user=>fetch('http://'+process.env.FIRESTORE_EMULATOR_HOST+'/v1/projects/'+project+
    '/databases/(default)/documents/teams/'+teamId+'/live/changes',{headers:{Authorization:'Bearer '+user.idToken}});
  if(process.env.FIRESTORE_EMULATOR_HOST){
    assert.equal((await permissions(thirdMember)).status,200);
    assert.equal((await permissions(outsider)).status,403);
  }
  console.log('PASS: 4 tài khoản, riêng tư của báo cáo, @AI và tín hiệu Firestore.');
  const completed = await ok(member, 'task', taskScope);
  assert.equal(completed.status, 'done');
  assert.ok(completed.history.some(entry => entry.oldStatus === 'review' && entry.newStatus === 'done'));
  const firestore = await fetch('http://' + (process.env.FIRESTORE_EMULATOR_HOST || '127.0.0.1:8080') +
    '/v1/projects/' + project +
    '/databases/(default)/documents/teams/' + teamId, {
    headers: { Authorization: 'Bearer ' + member.idToken }
  });
  assert.equal(firestore.status, 403);
  if (/^127\.0\.0\.1:\d+$/.test(process.env.FIRESTORE_EMULATOR_HOST || '')) {
    const { initializeApp, deleteApp } = require('firebase-admin/app');
    const { getFirestore } = require('firebase-admin/firestore');
    const local = initializeApp({ projectId: project }, 'smoke');
    try {
      const db = getFirestore(local);
      const tasks = [
        { draftId: '0', title: 'Thiết kế', phase: 'Chuẩn bị', dependencies: [] },
        { draftId: '1', title: 'Triển khai', phase: 'Thực hiện', dependencies: ['0'] },
      ].map(row => ({ ...row, priority: 'medium', startDate, deadline, assigneeId: member.localId }));
      const suggestion = await db.collection('teams').doc(teamId)
        .collection('projects').doc(scope.projectId).collection('ai_suggestions')
        .add({ suggestionType: 'plan', status: 'pending', tasks, content: 'Đề xuất kiểm thử', createdAt: stamp });
      const confirmation = { ...scope, suggestionId: suggestion.id, tasks };
      assert.equal((await run(member, 'confirm', confirmation)).error.status, 'PERMISSION_DENIED');
      const results = await Promise.all([ok(leader, 'confirm', confirmation), ok(leader, 'confirm', confirmation)]);
      assert.deepEqual(results.map(result => result.count), [2, 2]);
      const projectStatus = await ok(leader, 'project', scope);
      assert.equal(projectStatus.summary.total, 5);
      const first = projectStatus.tasks.find(item => item.title === 'Thiết kế');
      const second = projectStatus.tasks.find(item => item.title === 'Triển khai');
      assert.deepEqual(second.dependencyIds, [first.id]);
      console.log('PASS: duyệt đề xuất, liên kết phụ thuộc và xác nhận đồng thời.');
    } finally {
      await deleteApp(local);
    }
  }
  await ok(leader, 'removeMember', { teamId, userId: member.localId });
  assert.equal((await run(member, 'project', scope)).error.status, 'PERMISSION_DENIED');
  assert.equal((await run(member, 'downloadChatFile', fileFields)).error.status, 'PERMISSION_DENIED');
  await ok(member, 'join', { code });
  assert.equal((await run(member, 'project', scope)).error.status, 'PERMISSION_DENIED');
  assert.equal((await ok(member, 'groupMessages', { teamId })).messages.some(row => row.taskId === task.id), false);
  await ok(leader,'transferLeader',{teamId,userId:secondMember.localId});
  assert.equal((await run(leader,'invite',{teamId})).error.status,'PERMISSION_DENIED');
  await ok(secondMember,'transferLeader',{teamId,userId:leader.localId});
  await ok(thirdMember,'leaveTeam',{teamId});
  if(process.env.FIRESTORE_EMULATOR_HOST)assert.equal((await permissions(thirdMember)).status,403);
  await ok(leader, 'revoke', { teamId, code });
  assert.equal((await run(outsider, 'join', { code })).error.status, 'FAILED_PRECONDITION');
  console.log('PASS: tài khoản, mã mời, quyền dự án, giao việc, trạng thái, lịch sử và Firestore Rules.');
}

// Test the cloud path without real credentials or any external API traffic.
async function checkModelContract(member, teamId, taskId) {
  const originalFetch = global.fetch;
  const originalKey = process.env.OPENAI_API_KEY;
  const originalProject = process.env.GCLOUD_PROJECT;
  try {
    process.env.GCLOUD_PROJECT = project;
    process.env.OPENAI_API_KEY = 'mocked-in-process';
    const { assistant } = require('../index');
    let payload;
    global.fetch = async (url, options) => {
      assert.equal(url, 'https://api.openai.com/v1/chat/completions');
      payload = JSON.parse(JSON.parse(options.body).messages[1].content);
      const answer = { content: 'Phản hồi kiểm thử', relatedTaskIds: [taskId, 'unrelated'], tasks: [] };
      return Response.json({choices: [{message: {content: JSON.stringify(answer)}}]});
    };
    const request = {auth: { uid: member.localId }, data: {teamId, source: 'group_chat', consent:true, question: 'Tóm tắt nhóm'}};
    const answer = await assistant.run(request);
    assert.equal(answer.engine, 'openai');
    assert.deepEqual(answer.relatedTaskIds, [taskId]);
    assert.equal(payload.groupMessages.some(message => message.text === 'Đã gửi bản nháp'), true);
    assert.equal(payload.groupMessages.some(message => message.kind === 'file'), false);
    assert.deepEqual(payload.tasks.map(task => task.id), [taskId]);
    global.fetch = async () => new Response(null, { status: 503 });
    const fallback = await assistant.run(request);
    assert.equal(fallback.engine, 'local');
    assert.match(fallback.content, /Đã gửi bản nháp/);
    console.log('PASS: giao tiếp OpenAI mô phỏng, lọc dữ liệu và dự phòng khi API lỗi.');
  } finally {
    global.fetch = originalFetch;
    if (originalKey === undefined) delete process.env.OPENAI_API_KEY;
    else process.env.OPENAI_API_KEY = originalKey;
    if (originalProject === undefined) delete process.env.GCLOUD_PROJECT;
    else process.env.GCLOUD_PROJECT = originalProject;
  }
}

main().catch(error => {
  console.error(error);
  process.exitCode = 1;
});