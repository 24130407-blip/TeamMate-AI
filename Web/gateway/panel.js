'use strict';
const el=id=>document.getElementById(id);
let previous;
const api=async(path='info')=>{
 const r=await fetch('/'+path,{method:'POST',headers:{'X-Owner':'TeamMate'}});
 if(!r.ok)throw Error();
 return r.json();
};
async function copy(text){
 try {await navigator.clipboard.writeText(text);el('feedback').textContent='Đã sao chép. Hãy dán vào cuộc trò chuyện riêng.';}
 catch{el('feedback').textContent='Trình duyệt chưa cho sao chép. Chọn Hiện mã để sao chép thủ công.';}
}
function button(text,fn,disabled=false){
 const b=document.createElement('button');b.textContent=text;b.onclick=fn;b.disabled=disabled;return b;
}
function closed(){
 el('state').textContent='Đã ngắt kết nối máy chủ';
 el('list').replaceChildren();el('url').removeAttribute('href');el('url').textContent='';
 el('copy').disabled=true;previous=null;
}
async function refresh(){
 try{
 const info=await api();
 if(previous===JSON.stringify(info))return;
 previous=JSON.stringify(info);
 el('state').textContent=info.status;
 el('expires').textContent='Tự tắt lúc '+new Date(info.expires).toLocaleString('vi-VN');
 el('url').textContent=info.url||'Chưa có đường dẫn Internet';
 if(info.url)el('url').href=info.url;else el('url').removeAttribute('href');
 el('copy').disabled=!info.url;el('copy').onclick=()=>copy(info.url);
 el('list').replaceChildren();
 info.members.forEach(({name,code},i)=>{
   const row=document.createElement('section'),left=document.createElement('div'),label=document.createElement('b'),value=document.createElement('code');
   label.textContent=name+(i===0?' · Trưởng nhóm':''); value.textContent='••••••••••••';
   left.append(label,document.createElement('br'),value);
   const right=document.createElement('div');right.className='flex';
   const reveal=button('Hiện mã',()=>{const show=value.textContent!==code;value.textContent=show?code:'••••••••••••';reveal.textContent=show?'Ẩn mã':'Hiện mã';});
   right.append(reveal,button('Sao chép mã',()=>copy(code)),button('Đổi mã',async()=>{if(confirm('Đăng xuất và đổi mã của '+name+'?')){await api('rotate/'+i);await refresh();}}),
     button('Sao chép lời mời',()=>copy('TeamMate AI · '+name+'\nMở bằng Safari hoặc Chrome\n'+info.url+'\nMã cá nhân\n'+code+'\nGiữ riêng mã này nhé.'),!info.url));
   row.append(left,right);el('list').append(row);
 });
 }catch{closed();}
}
el('stop').onclick=async()=>{if(confirm('Ngắt truy cập của cả nhóm ngay bây giờ?')){await api('stop');closed();}};
refresh();setInterval(refresh,4000);
