// Local demo only. All URLs and the Firebase Admin emulator address are loopback.
const {accountPassword}=require('../../../tools/accounts.cjs');
const assert = require('node:assert/strict');
const { initializeApp, deleteApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const isolated = process.argv.includes('--qwen-test');
process.env.FIRESTORE_EMULATOR_HOST = isolated ? '127.0.0.1:18080' : '127.0.0.1:8080';
const auth = ('http://127.0.0.1:' + (isolated ? 19099 : 9099)) + '/identitytoolkit.googleapis.com/v1/accounts:';
const workspace = ('http://127.0.0.1:' + (isolated ? 15001 : 5001)) + '/demo-teammate/us-central1/workspace';
const people = [
  ['Bảo','bao',accountPassword('bao'),[
    'Chốt yêu cầu và phạm vi MVP','Thiết kế mô hình dữ liệu Firestore',
    'Cấu hình phân quyền và môi trường Firebase','Tích hợp các module và build APK',
    'Diễn tập thuyết trình và rà soát bản demo']],
  ['Linh','linh',accountPassword('linh'),[
    'Thiết kế giao diện trợ lý AI','Xác định phạm vi dữ liệu theo vai trò',
    'Tích hợp trợ lý hỏi đáp tiến độ','Xây dựng màn hình báo cáo dự án',
    'Kiểm tra kịch bản hỏi đáp và báo cáo AI']],
  ['Hiệp','hiep',accountPassword('hiep'),[
    'Xây dựng màn hình dự án','Tạo luồng giao nhiệm vụ',
    'Đồng bộ trạng thái trên bảng Kanban','Tính số liệu Tổng quan',
    'Nghiệm thu bộ lọc và thao tác kéo thả']],
  ['Uyên','uyen',accountPassword('uyen'),[
    'Xây dựng màn hình đăng ký và đăng nhập','Tạo luồng chỉnh sửa hồ sơ',
    'Xây dựng quản lý nhóm và thành viên','Kiểm tra mã mời và luồng tham gia nhóm',
    'Chuẩn bị hướng dẫn giới thiệu ứng dụng']],
];
const help = [
  'Đi qua luồng tạo dự án, đăng nhập bằng từng vai trò và ghi lại kết quả trước buổi trình bày.',
  'Thử câu hỏi tiến độ, hỏi công việc cá nhân và đối chiếu câu trả lời với dữ liệu Kanban.',
  'Thử lọc theo thành viên, ưu tiên và hạn chót; kiểm tra lịch sử sau khi kéo thẻ qua các cột.',
  'Soạn các bước mở app, đăng nhập và nhập mã mời cho người dùng mới.',
];
const openStates = ['progress','progress','review','todo'];
const openPriorities = ['urgent','high','medium','low'];
const hour = 3600000;
const now = Date.now();
const startDate = now - 48 * hour;
const deadlineOffsets = [-12, 5, 28, 72];
const teamName = 'Nhóm phát triển TeamMate AI';
const projectName = 'Phát triển ứng dụng TeamMate AI';

async function post(url, payload, token) {
  const headers = { 'Content-Type': 'application/json' };
  if (token) headers.Authorization = 'Bearer ' + token;
  const response = await fetch(url, {method:'POST', headers, body: JSON.stringify(payload), signal:AbortSignal.timeout(55000)});
  return response.json();
}
async function call(user, action, fields = {}) {
  const result = await post(workspace, {data:{...fields,action}}, user.idToken);
  if (result.error) throw new Error(action + ': ' + result.error.status + ' ' + result.error.message);
  return result.result;
}
const roster = people.map(([name, alias, password]) => ({name, email: alias + '@teammate.test', password}));
async function createOrSignIn(person) {
  const payload = { email: person.email, password: person.password, returnSecureToken: true };
  let user = await post(auth + 'signUp?key=demo-key', payload);
  if (user.error?.message === 'EMAIL_EXISTS') {
    user = await post(auth + 'signInWithPassword?key=demo-key', payload);
  }
  if (!user.idToken) throw new Error(person.email + ': ' + user.error?.message);
  const home = await call(user, 'home');
  if (!home.profile) await call(user, 'profile', { fullName: person.name });
  return user;
}

async function main() {
  const users = await Promise.all(roster.map(createOrSignIn));
  assert.equal(new Set(users.map(user => user.localId)).size, roster.length);
  const [leader, ...members] = users;
  const home = await call(leader, 'home');
  const existingTeam = home.teams.find(team => team.name === teamName && team.role === 'leader');
  const team = existingTeam || await call(leader, 'createTeam', {
    name: teamName, description: 'Nhóm xây dựng và trình diễn ứng dụng TeamMate AI.',
  });
  const teamId = team.id;
  const initial = await call(leader, 'team', { teamId });
  const existingIds = new Set(initial.members.map(member => member.id));
  const toJoin = members.filter(member => !existingIds.has(member.localId));
  if (toJoin.length) {
    const { code } = await call(leader, 'invite', { teamId });
    for (const member of toJoin) await call(member, 'join', { code });
  }

  const current = await call(leader, 'team', { teamId });
  const existingProject = current.projects.find(project => project.name === projectName);
  const project = existingProject || await call(leader, 'saveProject', {
    teamId, name: projectName,
    description: 'Xây dựng ứng dụng Flutter quản lý nhóm, dự án và Kanban, có phân quyền Firebase và trợ lý AI.',
    startDate: startDate,
    deadline: now + 168 * hour,
    status: 'active', memberIds: members.map(member => member.localId),
  });
  for (const [index, user] of users.entries()) {
    const own = await call(user, 'home');
    const teamView = await call(user, 'team', { teamId });
    const detail = await call(user, 'project', { teamId, projectId: project.id });
    assert.equal(own.profile.fullName, roster[index].name);
    assert.equal(Boolean(detail.leader), index === 0);
    assert.equal(teamView.members.length, 4);
    assert.equal(detail.name, projectName);
  }
  console.log('4 tài khoản riêng vào được dự án. Bảo là trưởng nhóm.');
  await seedProgress(users, leader, team, project);
}

async function addProgress(author, scope, taskId, kind, content) {
  const detail = await call(author,'task',{...scope,taskId});
  if (!detail.comments.some(item => item.content === content)) {
    await call(author,'comment',{...scope,taskId,kind,content});
  }
}

async function seedProgress(users, leader, team, project) {
  const scope = {teamId:team.id,projectId:project.id};
  const before = await call(leader,'project',scope);
  const existing = new Map(before.tasks.map(row=>[row.title,row]));
  const open = [];
  async function create(title,description,priority,assigneeId,deadline) {
    const previous = existing.get(title);
    if(previous) return { id: previous.id, isNew: false };
    const row=await call(leader,'saveTask',{...scope,title,description,priority,assigneeId,startDate,deadline});
    return {id:row.id,isNew:true};
  }
  await Promise.all(people.map(async ([name,,,titles],i)=>{
    const user=users[i];
    for (const [j,title] of titles.entries()) {
      const completed = j < 4;
      const {id,isNew} = await create(title,
        completed ? 'Nhiệm vụ mẫu đã được Bảo nghiệm thu trong buổi kiểm thử TeamMate AI.' : help[i],
        completed ? ['medium','high','medium','low'][j] : openPriorities[i],
        user.localId,completed ? now-hour : now+deadlineOffsets[i]*hour);
      const status=completed?'done':openStates[i];
      if(isNew && status !== 'todo'){
        await call(user,'move',{...scope,taskId:id,status:'progress'});
        if(status==='review'){
          const uploadId='proof_'+id;
          const uri=('http://127.0.0.1:' + (isolated ? 19199 : 9199)) + '/v0/b/demo-teammate.appspot.com/o?name='+encodeURIComponent('incoming/'+user.localId+'/'+uploadId);
          const proof=Buffer.from('Kịch bản nghiệm thu Kanban (dữ liệu demo)\n1. Chọn dự án và mở Kanban.\n2. Lọc theo trạng thái và người phụ trách.\n3. Nhấn giữ thẻ, kéo sang cột kế tiếp.\n4. Đối chiếu trạng thái trong chi tiết và lịch sử.');
          const response=await fetch(uri,{method:'POST',headers:{Authorization:'Firebase '+user.idToken,
            'Content-Type':'application/octet-stream','X-Goog-Upload-Protocol':'raw'},body:proof});
          assert.ok(response.ok,'Không tải được tệp minh chứng lên Storage Emulator.');
          const file=await call(user,'publishAttachment',{...scope,taskId:id,uploadId,name:'Nghiem-thu-Kanban.txt',use:'report'});
          await call(user,'submitReport',{...scope,taskId:id,files:[file.id],clientId:'demo_review_01',
            result:'[Demo] Đã hoàn thành bộ lọc và thao tác kéo thả trên Kanban. Mời Bảo kiểm tra theo kịch bản đính kèm.',
            remaining:'Đối chiếu trên thiết bị thật.',obstacles:''});
        }
        if(status==='done'){
          await call(user,'move',{...scope,taskId:id,status:'review'});
          await call(leader,'move',{...scope,taskId:id,status:'done'});
        }
      }
      if(!completed) open[i]=id;
    }
  }));
  await addProgress(leader,scope,open[0],'progress','Demo: Đã chạy APK trên Pixel 8. Còn rà soát lần cuối trước khi thuyết trình.');
  await addProgress(users[1],scope,open[1],'progress','Demo: Đã kiểm tra cách đặt câu hỏi; còn đối chiếu báo cáo với dữ liệu thực tế.');
  await addProgress(users[2],scope,open[2],'progress','Demo: Tôi đã làm xong phần bộ lọc; hiện thẻ vẫn đang Chờ kiểm tra.');
  await addProgress(leader,scope,open[2],'comment','Demo: Bảo sẽ kiểm tra kéo thả và lịch sử rồi mới chuyển sang Hoàn thành.');

  const full=await call(leader,'project',scope);
  const s=full.summary;
  const local=initializeApp({projectId:'demo-teammate'},'seed-local-demo');
  try{
    await seedChat(users, team, project, full.tasks, getFirestore(local));
    const ref=getFirestore(local).collection('teams').doc(team.id).collection('projects').doc(project.id);
    const report=ref.collection('ai_reports').doc('bao-cao-demo-80');
    const proposal=ref.collection('ai_suggestions').doc('de-xuat-mau-kiem-thu');
    if(!(await report.get()).exists) await report.create({
      title:'[Mẫu] Báo cáo tiến độ TeamMate AI',createdBy:leader.localId,createdAt:now,shared:false,
      content:[
        'Dữ liệu mẫu để kiểm thử báo cáo và chia sẻ với thành viên.',
        'Tiến độ lúc tạo báo cáo: '+s.percent+'% ('+s.counts.done+'/'+s.total+' nhiệm vụ hoàn thành).',
        'Còn '+s.counts.todo+' việc chưa bắt đầu, '+s.counts.progress+' việc đang thực hiện, '+s.counts.review+' việc chờ kiểm tra; '+s.overdue.length+' việc quá hạn.',
        'Ưu tiên: rà soát bản demo quá hạn, kiểm tra bộ lọc Kanban và hoàn tất tài liệu giới thiệu.',
      ].join('\n\n'),
    });
    if(!(await proposal.get()).exists) await proposal.create({
      suggestionType:'plan',status:'pending',createdBy:leader.localId,createdAt:now,
      content:'Dữ liệu mẫu để thử quy trình duyệt đề xuất. Hai nhiệm vụ dưới đây chỉ được thêm vào dự án khi Bảo xác nhận.',
      tasks:[
        {draftId:'0',title:'Chuẩn bị bộ dữ liệu trình diễn',phase:'Chuẩn bị',description:'Soạn dữ liệu để trình diễn phân quyền và Kanban.',assigneeId:users[3].localId,priority:'medium',startDate:now,deadline:now+48*hour,dependencies:[]},
        {draftId:'1',title:'Tổng duyệt trên Pixel 8',phase:'Trình diễn',description:'Chạy lại ứng dụng với bộ dữ liệu trình diễn.',assigneeId:leader.localId,priority:'high',startDate:now+48*hour,deadline:now+72*hour,dependencies:['0']},
      ],
    });
  } finally {
    await deleteApp(local);
  }
  const fresh=await call(leader,'project',scope);
  assert.ok(fresh.reports.some(report=>report.id==='bao-cao-demo-80'));
  assert.ok(fresh.suggestions.some(item=>item.id==='de-xuat-mau-kiem-thu'));
  for(let i=0;i<users.length;i++){
    const personal=await call(users[i],'project',scope);
    const own=personal.tasks.filter(task=>task.assigneeId===users[i].localId);
    console.log(people[i][0]+': '+own.filter(task=>task.status==='done').length+'/'+own.length+' hoàn thành');
  }
  console.log('DEMO: '+JSON.stringify(fresh.summary));
}
// Rebuild only the demo group's history from existing verified task events.
// Never change task state to simulate a completion.
async function seedChat(users, team, project, tasks, db) {
  const teamId = team.id;
  const messages = db.collection('teams').doc(teamId).collection('group_messages');
  const history = await messages.get();
  const rows = history.docs.map(doc => doc.data());
  const names = new Map(users.map((user, i) => [user.localId, people[i][0]]));
  for (const task of tasks.filter(t => t.status === 'done' || t.status === 'review')) {
    const kind = task.status === 'done' ? 'completion' : 'review';
    if (rows.some(row => row.taskId === task.id && row.kind === kind)) continue;
    const detail = await call(users[0], 'task', { teamId, projectId: project.id, taskId: task.id });
    const event = detail.history.find(row => row.activityType === 'status' && row.newStatus === task.status);
    if (!event || !names.has(event.uid)) continue;
    const ref = messages.doc('history-' + task.id + '-' + kind);
    await ref.create({ kind, projectId: project.id, projectName: project.name, taskId: task.id,
      taskTitle: task.title, authorId: event.uid, author: names.get(event.uid), createdAt: event.createdAt,
      assignee: names.get(task.assigneeId) || 'Chưa phân công' });
  }
  const texts = [
    [1, '[Demo] Mình sẽ đối chiếu câu trả lời của trợ lý với bảng Kanban.'],
    [2, '[Demo] Mình đã gửi phần bộ lọc và kéo thả để Bảo kiểm tra.'],
    [3, '[Demo] Mình gửi các bước chạy thử ứng dụng nhé.'],
  ];
  for (const [index, text] of texts) {
    if (!rows.some(row => row.text === text)) await call(users[index], 'sendGroupMessage', { teamId, text });
  }
  const name = 'Kich-ban-demo.txt';
  const bytes = Buffer.from([
    'TeamMate AI • Kịch bản trình diễn',
    '1. Đăng nhập Bảo và kiểm tra tiến độ.',
    '2. Mở Trò chuyện nhóm để gửi tin nhắn và tải tệp.',
    '3. Nhấn Tóm tắt, sau đó xem nhiệm vụ đang chờ duyệt.',
    '4. Khi Bảo duyệt xong, quay lại trò chuyện để xem báo cáo.',
  ].join('\r\n')).toString('base64');
  const attachment = rows.find(row => row.fileName === name && row.authorId === users[3].localId)
    || await call(users[3], 'uploadChatFile', { teamId, name, bytes });
  if (attachment.id) {
    const file = await call(users[0], 'downloadChatFile', { teamId, messageId: attachment.id });
    assert.equal(file.bytes, bytes);
  }
  const page = await call(users[2], 'groupMessages', { teamId });
  console.log('Đã kiểm tra tin nhắn, tệp và báo cáo mẫu trong nhóm. Tổng số mục trên trang đầu', page.messages.length);
}

main().catch(error=>{console.error(error);process.exitCode=1;});
