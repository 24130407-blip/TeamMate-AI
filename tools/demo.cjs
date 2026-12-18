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


const {accounts}=require('./accounts.cjs');
async function main(){
 const users=[];
 for(const [email,password] of Object.entries(accounts())){
   const data={email,password,returnSecureToken:true};
   let u=await post(auth,data);
   if(u.error?.message==='EMAIL_EXISTS')u=await post(auth.replace('signUp','signInWithPassword'),data);
   assert.ok(u.idToken,'Không thể tạo hoặc đăng nhập tài khoản demo');
   await ok(u,'profile',{fullName:['Bảo','Linh','Hiệp','Uyên'][users.length]});
   users.push(u);
 }
 const leader=users[0], name='Nhóm phát triển TeamMate AI';
 const h=await ok(leader,'home');
 const team=h.teams.find(t=>t.name===name&&t.role==='leader')||await ok(leader,'createTeam',{name});
 for(const user of users.slice(1)){
   if((await ok(user,'home')).teams.some(t=>t.id===team.id))continue;
   const {code}=await ok(leader,'invite',{teamId:team.id});
   await ok(user,'join',{code});
 }
 console.log('Đã chuẩn bị nhóm demo 4 người.');
}
main().catch(e=>{console.error(e.message);process.exitCode=1});
