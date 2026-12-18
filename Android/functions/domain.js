const { predict, mentionedMember } = require('./local-assistant');
const statuses = ['todo', 'progress', 'review', 'done'];
const priorities = ['low', 'medium', 'high', 'urgent'];

function summarize(tasks, now = Date.now()) {
  const counts = Object.fromEntries(statuses.map(status => [status, 0]));
  const overdue = [];
  const upcoming = [];
  const stalled = [];
  for (const task of tasks) {
    counts[task.status]++;
    if (task.status === 'done') continue;
    if (task.deadline < now) overdue.push(task.id);
    else if (task.deadline <= now + 7 * 86400000) upcoming.push(task.id);
    if (['progress', 'review'].includes(task.status) &&
        now - task.updatedAt >= 3 * 86400000) stalled.push(task.id);
  }
  return { counts, overdue, upcoming, stalled, total: tasks.length,
    percent: tasks.length ? Math.round(100 * counts.done / tasks.length) : 0 };
}

function memberCanMove(from, to) {
  return (from === 'todo' && to === 'progress') ||
    (from === 'progress' && to === 'review') ||
    (from === 'review' && to === 'progress');
}

function summarizeForAssistant(context, question, mode) {
  const { summary, project, week, people, byMember, tasks } = context;
  const result = (lines, related = []) => ({
    content: lines.join('\n\n').slice(0, 12000),
    relatedTaskIds: related.slice(0, 8).map(task => task.id),
    tasks: [],
  });
  if (mode === 'plan' || mode === 'assign') {
    return result(['Chức năng tạo đề xuất cần dịch vụ AI kết nối thành công. Bạn có thể thử quy trình duyệt bằng đề xuất mẫu đã có trong dự án.']);
  }
  const recent = context.groupMessages?.slice(0, 6).map(message => {
    const text = message.text.replace(/\s+/g, ' ').slice(0, 160);
    const prefix = message.kind === 'completion' ? 'Đã hoàn thành: ' :
      message.kind === 'review' ? 'Chờ kiểm tra: ' : '';
    if (message.kind === 'completion') {
      return '• ' + prefix + text + (message.assignee ? ' · Phụ trách ' + message.assignee : '') + ' · ' + message.author + ' đã duyệt';
    }
    return '• ' + message.author + ' · ' + prefix + text;
  }) || [];
  if (recent.length && !summary.total) return result(['Trao đổi gần đây:\n' + recent.join('\n')]);
  if (!summary.total) return result(['Chưa có dữ liệu nhiệm vụ cập nhật trong phạm vi truy cập.']);

  const date = value => new Date(value).toLocaleDateString('vi-VN', { timeZone: 'Asia/Ho_Chi_Minh' });
  const overview = project.name + ' · ' + summary.percent + '% (' +
    summary.counts.done + '/' + summary.total + ' nhiệm vụ hoàn thành trong phạm vi bạn xem được). ' +
    summary.counts.todo + ' chưa bắt đầu, ' + summary.counts.progress + ' đang thực hiện, ' +
    summary.counts.review + ' chờ kiểm tra, ' + summary.overdue.length + ' quá hạn.';
  const taskList = items => items.slice(0, 8).map(task => '• ' + task.title + ' · hạn ' + date(task.deadline)).join('\n');
  const overdue = tasks.filter(task => summary.overdue.includes(task.id)).sort((a, b) => a.deadline - b.deadline);
  const overdueLine = overdue.length ? 'Việc quá hạn:\n' + taskList(overdue) : '';
  if (context.fromChat && mode === 'ask') {
    const next = tasks.filter(task => task.status !== 'done').sort((a, b) => a.deadline - b.deadline).slice(0, 4);
    return result([overview, recent.length ? 'Trao đổi gần đây:\n' + recent.join('\n') : 'Chưa có trao đổi bằng văn bản.',
      next.length ? 'Việc cần theo dõi:\n' + taskList(next) : '', 'Chỉ nhiệm vụ đã được duyệt mới được tính hoàn thành.'].filter(Boolean), next);
  }

  if (mode === 'report') {
    const members = people.map(person => {
      const progress = byMember[person.id];
      return person.fullName + ' · ' + progress.counts.done + '/' + progress.total + ' hoàn thành.';
    });
    return result([overview,
      'Tuần ' + date(week.start) + '–' + date(week.endExclusive - 1) + ' · ' +
        week.officiallyCompleted + ' nhiệm vụ được ghi nhận hoàn thành.',
      members.join('\n'), overdueLine, 'Khó khăn đã ghi nhận:\n'+(tasks.flatMap(t=>(t.reports||[]).filter(r=>r.obstacles).map(r=>'• '+t.title+' · '+r.obstacles)).slice(0,5).join('\n')||'Chưa ghi nhận.'),
      'Việc cần theo dõi tiếp:\n'+(taskList(tasks.filter(t=>t.status!=='done').sort((a,b)=>a.deadline-b.deadline))||'Đã hoàn tất.')].filter(Boolean), overdue);
  }
  const questionKey=question.toLowerCase().normalize('NFD').replace(/\p{M}/gu,'').replace(/đ/g,'d');
  // "tới đâu" and "tôi" become identical after removing Vietnamese accents.
  const personalQuestion=/(^|\s)tôi(?=\s|[.,!?]|$)/iu.test(question) ||
    /\bcua minh\b/.test(questionKey) || /\btoi\b/.test(questionKey.replace(/\btoi (dau|han|ngay|tuan|thang)\b/g,''));
  if(context.uid && personalQuestion && !/nhom (cua )?toi|du an (cua )?toi/.test(questionKey)){
    const own=tasks.filter(t=>t.assigneeId===context.uid);
    const open=own.filter(t=>t.status!=='done').sort((a,b)=>a.deadline-b.deadline);
    const done=own.filter(t=>t.status==='done');
    const total=byMember?.[context.uid];
    const personal= /qua han|tre han/.test(questionKey) ? open.filter(t=>summary.overdue.includes(t.id)):
      /hom nay/.test(questionKey)?open.filter(t=>date(t.deadline)===date(Date.now())):
      /tuan nay/.test(questionKey)?week.assignedToMeDue:/da (hoan thanh|xong)/.test(questionKey)?done:open;
    return result(['Công việc của bạn · '+(total?.counts.done??done.length)+'/'+(total?.total??own.length)+' đã hoàn thành.',
      personal.length?personal.length+' nhiệm vụ phù hợp:\n'+taskList(personal):'Không có nhiệm vụ phù hợp trong phạm vi tra cứu.'],personal);
  }
  if(/bao cao tuan/.test(questionKey) && people?.length && context.leader) return summarizeForAssistant(context,question,'report');
  const intent = predict(question);
  const member = mentionedMember(people || [], question);
  if (member) {
    const progress = byMember[member.id];
    const own = tasks.filter(task => task.assigneeId === member.id);
    const lines = [member.fullName + ' · ' + progress.counts.done + '/' + progress.total +
      ' nhiệm vụ hoàn thành. Có ' + progress.overdue.length + ' việc quá hạn.'];
    const labels = { done: 'Đã hoàn thành', review: 'Chờ kiểm tra', progress: 'Đang thực hiện', todo: 'Chưa bắt đầu' };
    for (const [state, title] of Object.entries(labels)) {
      const group = own.filter(task => task.status === state);
      if (group.length) lines.push(title + ':\n' + taskList(group));
    }
    if (own.length < progress.total) lines.push('Chỉ liệt kê các nhiệm vụ có trong dữ liệu chi tiết.');
    return result(lines, own);
  }
  if (intent === 'workload' && people?.length) {
    const lines = people.map(person => {
      const s = byMember[person.id];
      return '• ' + person.fullName + ' · ' + s.counts.done + '/' + s.total + ' hoàn thành, ' + s.overdue.length + ' quá hạn.';
    });
    return result([overview, lines.join('\n')], overdue);
  }
  if (['review', 'done', 'pending'].includes(intent)) {
    const matching = tasks.filter(task => intent === 'pending' ? task.status !== 'done' : task.status === intent);
    const title = { review: 'Chờ kiểm tra', done: 'Đã hoàn thành', pending: 'Chưa hoàn thành' }[intent];
    const count = intent === 'pending' ? summary.total - summary.counts.done : summary.counts[intent];
    return result([title + ' · ' + count + ' nhiệm vụ.', taskList(matching)].filter(Boolean), matching);
  }
  if (intent === 'personal') {
    const personal = week.assignedToMeDue;
    return result(personal.length ? ['Việc của bạn đến hạn trong tuần:\n' + taskList(personal)] :
      ['Bạn chưa có nhiệm vụ đang mở đến hạn trong tuần này.'], personal);
  }
  if (intent === 'risk') {
    const pending = summary.total - summary.counts.done;
    const stalled = summary.stalled.length;
    const risk = !pending ? 'Mọi nhiệm vụ trong phạm vi này đã hoàn thành.' :
      summary.overdue.length ? 'Đã có việc quá hạn. Hãy ưu tiên xử lý các việc này.' :
      'Chưa có việc quá hạn. Còn ' + pending + ' việc cần theo dõi trước hạn.';
    const unassigned=tasks.filter(t=>!t.assigneeId&&t.status!=='done');
    const heavy=(people||[]).map(p=>({name:p.fullName,pending:byMember[p.id].total-byMember[p.id].counts.done})).filter(p=>p.pending>=4);
    return result([overview,risk,heavy.length?'Nên trao đổi lại khối lượng công việc với '+heavy.map(p=>p.name+' ('+p.pending+' việc mở)').join(', ')+'.':'',summary.upcoming.length+' việc đến hạn trong 7 ngày tới.',unassigned.length?'Cần phân công:\n'+taskList(unassigned):'',stalled ? stalled + ' việc đang làm hoặc chờ duyệt chưa cập nhật gần đây.' : '',
      overdueLine].filter(Boolean), overdue);
  }
  if (intent === 'unknown') return result(['Mình có thể tra tiến độ, việc chờ duyệt, việc trong tuần và rủi ro trễ hạn. Bạn thử hỏi “Việc nào chờ kiểm tra?” nhé.']);
  const perPerson=(people||[]).map(p=>{
    const member=byMember[p.id];
    const active=tasks.find(t=>t.assigneeId===p.id && t.status!=='done');
    return '• '+p.fullName+' · '+member.counts.done+'/'+member.total+' xong'+(active?' · '+active.title:'');
  });
  const next=tasks.filter(t=>t.status!=='done').sort((a,b)=>a.deadline-b.deadline || priorities.indexOf(b.priority)-priorities.indexOf(a.priority)).slice(0,3);
  return result([overview, perPerson.join('\n'), overdueLine || (next.length?'Nên theo dõi trước:\n'+taskList(next):'')].filter(Boolean), overdue.length?overdue:next);
}

module.exports = { statuses, priorities, summarize, memberCanMove, summarizeForAssistant };