'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {ready,generate,uniquePerson}=require('./qwen');
const {summarize,summarizeForAssistant}=require('./domain');
const startDate=Date.now()-86400000;
const deadline=Date.now()+86400000;
function sample(){
  const tasks=[
    {id:'first',title:'Tạo video',status:'progress',assigneeId:'a',deadline,priority:'high'},
    {id:'second',title:'Duyệt giao diện',status:'review',pendingReportId:'report',assigneeId:'b',deadline,priority:'high'},
    {id:'third',title:'Họp nhóm',status:'done',assigneeId:'b',deadline},
  ];
  const people=[{id:'a',fullName:'Uyên'},{id:'b',fullName:'Hiệp'}];
  return {tasks,people,uid:'a',scopeType:'project',leader:true,history:[],project:{name:'Dự án',startDate,deadline},
    summary:summarize(tasks),byMember:Object.fromEntries(people.map(p=>[p.id,summarize(tasks.filter(t=>t.assigneeId===p.id))]))};
}
const answer=content=>({ok:true,json:async()=>({choices:[{message:{content}}]})});
test('Requires the local Qwen alias and does not follow redirects',async()=>{
  assert.equal(await ready(async(url,options)=>{
    assert.equal(url,'http://127.0.0.1:18673/v1/models');
    assert.equal(options.redirect,'error');
    return {ok:true,json:async()=>({data:[{id:'different'}]})};
  }),false);
  assert.equal(await ready(async()=>{throw Error('offline');}),false);
});
test('Personal advice uses only the matching task and cannot change progress',async()=>{
  const ctx=sample(),question='Tôi cần làm gì?';
  const base=summarizeForAssistant(ctx,question,'ask');
  const result=await generate(ctx,question,'ask',base,async(url,{headers,body,redirect})=>{
    assert.equal(url,'http://127.0.0.1:18673/v1/chat/completions');
    assert.equal(redirect,'error');
    assert.deepEqual(Object.keys(headers),['Content-Type']);
    assert.match(body,/Tạo video/);
    assert.doesNotMatch(body,/Hiệp|Duyệt giao diện|Họp nhóm/);
    return answer(JSON.stringify({step:'Quay thử màn hình.'}));
  });
  assert.ok(result.content.startsWith(base.content));
  assert.match(result.content,/Quay thử/);
  assert.deepEqual(result.relatedTaskIds,['first']);
  assert.equal(await generate(ctx,question,'ask',base,async()=>answer('{"step":"Đã hoàn thành 99%"}')),null);
});
test('Each next step has exactly one owner and task as input',async()=>{
  const ctx=sample(),question='Nhóm mình đang làm tới đâu rồi?';
  const base=summarizeForAssistant(ctx,question,'ask');
  const prompts=[];
  const result=await generate(ctx,question,'ask',base,async(_,options)=>{
    const task=JSON.parse(JSON.parse(options.body).messages[1].content).task;
    prompts.push(task);
    return answer(JSON.stringify({step:'Thử '+task}));
  });
  assert.deepEqual(prompts,['Tạo video','Duyệt giao diện']);
  assert.match(result.content,/Uyên · Thử Tạo video/);
  assert.match(result.content,/Hiệp · Thử Duyệt giao diện/);
});
test('Chat summary excludes files, private history and unrelated tasks',async()=>{
  const ctx={...sample(),fromChat:true,history:[{content:'SECRET'}],groupMessages:[]};
  assert.equal(await generate(ctx,'Tóm tắt','ask',{},async()=>assert.fail('no messages')),null);
  ctx.groupMessages=[{kind:'text',author:'Hiệp',text:'Đã kiểm tra',bytes:'SECRET'}];
  const result=await generate(ctx,'Tóm tắt','ask',{},async(_,options)=>{
    assert.doesNotMatch(options.body,/SECRET|Tạo video/);
    return answer('<think>hidden</think>{"topic":"Kiểm tra","important":[1]}');
  });
  assert.match(result.content,/Hiệp · Đã kiểm tra/);
  assert.doesNotMatch(result.content,/hidden/);
});
test('Only open assignable tasks can be proposed, with unique owners',async()=>{
  const ctx=sample();
  const result=await generate(ctx,'Phân công','assign',{},async(_,options)=>{
    assert.doesNotMatch(options.body,/Duyệt giao diện|Họp nhóm/);
    return answer(JSON.stringify({tasks:[{number:1,owner:'Hiệp'},{number:1,owner:'Uyên'},{number:2,owner:'Uyên'}]}));
  });
  assert.deepEqual(result.tasks,[{taskId:'first',assigneeId:'b'}]);
  assert.equal(uniquePerson([...ctx.people,{id:'x',fullName:'Hiệp'}],'Hiệp'),'');
  await assert.rejects(()=>generate({...ctx,leader:false},'Lập kế hoạch','plan',{}),/Invalid scope/);
});
test('Truncated model output is never presented as a completed answer',async()=>{
  await assert.rejects(()=>generate(sample(),'Xin chào','ask',{content:'',relatedTaskIds:[]},async()=>({
    ok:true,json:async()=>({choices:[{finish_reason:'length',message:{content:'...'}}]})
  })),/Incomplete/);
});
test('Risk analysis uses recorded obstacles and cannot invent causes or recommend unnecessary transfers',async()=>{
  const {inspect,balance}=require('./qwen');
  const result=await inspect('risk',{people:[{name:'Bảo',open:1},{name:'Hiệp',open:1}],
    risks:[{owner:'Bảo',task:'Giới thiệu',state:'progress',late:true,obstacle:''},{owner:'Hiệp',task:'Duyệt',state:'review',late:false,obstacle:'Thiếu mẫu'}]},
    {request:async()=>answer('{"step":"Thiếu thiết bị iOS?"}')});
  assert.match(result,/Chưa ghi nhận nguyên nhân/);
  assert.match(result,/Thiếu mẫu/);
  assert.doesNotMatch(result,/iOS/);
  assert.match(result,/chênh lệch tối đa/);
  assert.match(balance([{name:'Bảo',open:5},{name:'Linh',open:1}]),/nhờ Linh/);
});
