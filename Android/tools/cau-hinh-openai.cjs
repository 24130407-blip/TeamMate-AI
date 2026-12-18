'use strict';
// Run this on the Windows computer hosting the Firebase emulators, never in Flutter.
const fs = require('node:fs');
const path = require('node:path');
const { randomUUID } = require('node:crypto');
const { Writable } = require('node:stream');
const readline = require('node:readline');

function readHidden(input = process.stdin) {
  if (!input.isTTY) throw new Error('tty');
  return new Promise(resolve => {
    const sink = new Writable({write(_chunk, _encoding, done) { done(); }});
    const rl = readline.createInterface({input, output:sink, terminal:true, historySize:0});
    let answer='';
    rl.once('line', line => { answer=line.trim(); rl.close(); });
    rl.once('SIGINT', () => rl.close());
    rl.once('close', () => { sink.end(); resolve(answer); });
  });
}

function mergeSecret(previous, value) {
  const lines = previous.split(/\r?\n/);
  const locations = [];
  lines.forEach((line,i) => {
    if(/^\s*(?:export\s+)?OPENAI_API_KEY\s*=/.test(line)) locations.push(i);
  });
  if(locations.length>1) throw new Error('duplicate');
  const setting = 'OPENAI_API_KEY=' + value;
  if(locations.length===1) lines[locations[0]]=setting;
  else lines.unshift(setting);
  return lines.join('\n').replace(/\n*$/,'\n');
}

function saveLocal(directory, value) {
  const file = path.join(directory,'.secret.local');
  const staging = file+'.tmp-'+randomUUID();
  const old = fs.existsSync(file) ? fs.readFileSync(file,'utf8') : '';
  const next = mergeSecret(old,value);
  try {
    fs.writeFileSync(staging,next,{flag:'wx',mode:0o600});
    fs.renameSync(staging,file);
  } finally {
    fs.rmSync(staging,{force:true});
  }
}

async function probe(value, request=fetch) {
  const response = await request('https://api.openai.com/v1/chat/completions',{
    method:'POST', redirect:'error', signal:AbortSignal.timeout(20000),
    headers:{Authorization:'Bearer '+value,'Content-Type':'application/json'},
    body:JSON.stringify({model:'gpt-4.1-mini',store:false,max_completion_tokens:24,
      response_format:{type:'json_object'},
      messages:[{role:'user',content:'Reply only with a JSON object containing ok set to true.'}]})
  });
  if(!response.ok){
    await response.body?.cancel();
    return response.status;
  }
  const reply=await response.json();
  try {
    return JSON.parse(reply.choices[0].message.content).ok===true ? 200 : 0;
  } catch { return 0; }
}

async function main() {
  const dir = path.join(__dirname,'..','functions');
  const index = path.join(dir,'index.js');
  if(!fs.existsSync(index)) throw new Error('missing');
  console.log('TeamMate AI  |  Kết nối OpenAI cho Firebase Emulator\n');
  console.log('1. Thu hồi khóa đã chia sẻ. Tạo khóa mới tại https://platform.openai.com/api-keys');
  console.log('2. Dán khóa MỚI ở đây. Khi nhập, màn hình sẽ không hiện ký tự nào.');
  console.log('3. Enter để gửi một câu thử ngắn đến OpenAI (có thể tính phí).');
  console.log('   Không gửi dữ liệu nhóm. Để trống rồi Enter để thoát.');
  console.log('   Nếu thành công, khóa sẽ được lưu dạng văn bản trong functions/.secret.local.');
  console.log('   Giữ tệp này ở máy chủ, không đưa vào ZIP hoặc gửi cho người khác.\n');
  if(fs.existsSync(path.join(dir,'.secret.local'))) console.log('Đã có tệp cục bộ. Khóa mới hợp lệ sẽ thay khóa cũ.');
  process.stdout.write('Khóa mới (ẩn): ');
  const value=await readHidden();
  console.log();
  if(!value){console.log('Đã hủy, không thay đổi cấu hình.');return;}
  if(!/^sk-[A-Za-z0-9_-]{16,512}$/.test(value)){
    console.log('Định dạng không hợp lệ. Chỉ dán giá trị khóa OpenAI, không thêm khoảng trắng hay tên biến.');
    process.exitCode=1;return;
  }
  console.log('Đang thử gpt-4.1-mini trên api.openai.com…');
  let status;
  try { status=await probe(value); }
  catch { console.log('Không thể kiểm tra kết nối. Chưa lưu khóa. Hãy kiểm tra mạng rồi thử lại.');process.exitCode=1;return; }
  if(status!==200){
    const explanation={
      401:'OpenAI từ chối khóa. Kiểm tra đúng nhà cung cấp và khóa mới.',
      403:'Không được phép gọi mô hình. Kiểm tra quyền API của dự án.',
      404:'Tài khoản chưa truy cập được mô hình gpt-4.1-mini.',
      429:'Kiểm tra hạn mức, số dư API và giới hạn lượt gọi trên OpenAI Platform.'
    }[status] || 'Dịch vụ chưa trả về kết quả như mong đợi.';
    console.log('Chưa lưu khóa. '+(status?'HTTP '+status+'. ':'')+explanation);
    process.exitCode=1;return;
  }
  saveLocal(dir,value);
  console.log('OpenAI đã trả lời. Đã lưu khóa mới trên máy chủ.');
  // The Functions emulator watches source timestamps but ignores dotfiles.
  try {
    const now=new Date();fs.utimesSync(index,now,now);
  } catch { console.log('Cần khởi động lại Firebase Emulator để nhận khóa.'); }
  console.log('Bản demo mặc định dùng Qwen3 cục bộ. Nếu chọn dùng OpenAI, dừng Firebase bằng Ctrl+C và chờ lưu xong.');
  console.log('Trong PowerShell, đặt $env:TEAMMATE_AI_PROVIDER="openai" rồi khởi động lại máy chủ trong cùng cửa sổ.');
  console.log('Mở lại TeamMate AI và kiểm tra nhãn OpenAI trước khi nhập dữ liệu.');
}
if(require.main===module)main().catch(()=>{
  console.error('Không hoàn tất cấu hình. Hãy chạy trong cửa sổ riêng có quyền ghi vào thư mục functions.');
  process.exitCode=1;
});
module.exports={readHidden,mergeSecret,saveLocal,probe};