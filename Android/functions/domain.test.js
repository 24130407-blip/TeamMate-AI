const { test } = require('node:test');
const assert = require('node:assert/strict');
const { summarize, memberCanMove, summarizeForAssistant } = require('./domain');
const { predict, mentionedMember } = require('./local-assistant');

test('Vietnamese intent classifier distinguishes delays, finished work and review', () => {
  assert.equal(predict('Công việc nào đang bị trễ deadline?'), 'risk');
  assert.equal(predict('Việc nào còn chờ duyệt vậy?'), 'review');
  assert.equal(predict('Đã hoàn thành những việc nào?'), 'done');
  assert.equal(predict('Việc nào chưa hoàn thành?'), 'pending');
  assert.equal(predict('Tiến độ từng thành viên ra sao?'), 'workload');
  assert.equal(mentionedMember([{fullName: 'Bảo'}], 'Báo cáo tiến độ'), null);
  assert.equal(mentionedMember([{fullName: 'Bảo'}], 'Nhóm xong bao nhiêu phần trăm?'), null);
});

test('member summary excludes other assignees and distinguishes review from completion', () => {
  const tasks = [{ id: 'a', assigneeId: 'u', title: 'Slide', status: 'review', deadline: 100 },
    { id: 'b', assigneeId: 'l', title: 'API', status: 'done', deadline: 100 }];
  const answer = summarizeForAssistant({ project: {name: 'Demo'}, tasks, people: [{ id: 'u', fullName: 'Uyên' }],
    summary: summarize(tasks), byMember: { u: summarize(tasks.slice(0, 1)) } }, 'Uyên đã làm xong gì?', 'ask');
  assert.match(answer.content, /0\/1/);
  assert.match(answer.content, /Chờ kiểm tra/);
  assert.doesNotMatch(answer.content, /API/);
  assert.deepEqual(answer.relatedTaskIds, ['a']);
});

test('assistant answers suggested questions using the tasks and scope supplied by the backend', () => {
  const deadline = 1797206400000;
  const tasks = [
    { id: 'a', title: 'Tập demo', status: 'progress', deadline },
    { id: 'b', title: 'Đăng nhập', status: 'done', deadline },
  ];
  const context = {
    scopeType: 'team', project: { name: 'TeamMate AI' },
    tasks, summary: summarize(tasks, deadline + 1),
    week: { assignedToMeDue: [tasks[0]] },
  };
  assert.match(summarizeForAssistant(context, 'Nhóm mình đang làm tới đâu rồi?', 'ask').content, /50%/);
  assert.match(summarizeForAssistant(context, 'Tuần này tôi cần làm gì?', 'ask').content, /Tập demo/);
  const risk = summarizeForAssistant(context, 'Có nguy cơ trễ hạn không?', 'ask');
  assert.match(risk.content, /Đã có việc quá hạn/);
  assert.deepEqual(risk.relatedTaskIds, ['a']);
  assert.deepEqual(summarizeForAssistant(context, 'Chia nhỏ dự án', 'plan').tasks, []);
});

test('official completion, overdue and stalled counts use task status', () => {
  const day = 86400000;
  const now = 10 * day;
  const summary = summarize([
    { id: 'a', deadline: now - 1, status: 'done', updatedAt: now },
    { id: 'b', deadline: now - 1, status: 'progress', updatedAt: now - 4 * day },
    { id: 'c', deadline: now + day, status: 'review', updatedAt: now },
    { id: 'd', deadline: now + 8 * day, status: 'todo', updatedAt: now, selfReportedDone: true }
  ], now);
  assert.deepEqual(summary.counts, { todo: 1, progress: 1, review: 1, done: 1 });
  assert.deepEqual(summary.overdue, ['b']);
  assert.deepEqual(summary.upcoming, ['c']);
  assert.deepEqual(summary.stalled, ['b']);
  assert.equal(summary.percent, 25);
  assert.equal(summarize([]).percent, 0);
});

test('members can submit work for review but cannot mark it officially complete', () => {
  assert.equal(memberCanMove('todo', 'progress'), true);
  assert.equal(memberCanMove('progress', 'review'), true);
  assert.equal(memberCanMove('review', 'progress'), true);
  for (const status of ['todo', 'progress', 'review']) assert.equal(memberCanMove(status, 'done'), false);
});

test('phân biệt tới đâu với tôi, trả lời theo đúng phạm vi của tài khoản',()=>{
  const tasks=[{id:'a',title:'API',deadline:Date.now()+60000,assigneeId:'u',status:'progress'},
    {id:'b',title:'Thiết kế',deadline:Date.now()+90000,assigneeId:'v',status:'done'}];
  const ctx={uid:'u',leader:true,project:{name:'Demo'},summary:summarize(tasks),tasks,
    people:[{id:'u',fullName:'Bảo'},{id:'v',fullName:'Uyên'}],byMember:{u:summarize([tasks[0]]),v:summarize([tasks[1]])}};
  assert.match(summarizeForAssistant(ctx,'Nhóm mình làm tới đâu rồi?','ask').content,/50%/);
  assert.match(summarizeForAssistant(ctx,'Tôi còn bao nhiêu việc?','ask').content,/0\/1/);
  assert.doesNotMatch(summarizeForAssistant(ctx,'Tôi còn bao nhiêu việc?','ask').content,/Thiết kế/);
});

test('kiểm tra loại tệp và biên dung lượng 20 MiB',()=>{
  const {validateFile}=require('./attachments');
  assert.equal(validateFile('A.PDF',Buffer.from('%PDF-1.4')),'application/pdf');
  assert.equal(validateFile('A.pdf',Buffer.from('text')),null);
  assert.equal(validateFile('A.png',Buffer.from('text')),null);
  assert.equal(validateFile('A.zip',Buffer.from('PK')),null);
  assert.equal(validateFile('A.txt',Buffer.alloc(20*1024*1024,65)),'text/plain');
  assert.equal(validateFile('A.txt',Buffer.alloc(20*1024*1024+1,65)),null);
});