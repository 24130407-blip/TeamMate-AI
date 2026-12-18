'use strict';
const fs=require('node:fs');
const path=require('node:path');
async function backup(){
 const hub='http://127.0.0.1:4400';
 const services=await (await fetch(hub+'/emulators')).json();
 if(services.auth?.port!==9099||services.firestore?.port!==8080||services.functions?.port!==5001||services.storage?.port!==9199)throw Error('Dịch vụ chưa sẵn sàng.');
 const destination=path.resolve(__dirname,'../../.local','teammate-snapshot-'+Date.now());
 if(fs.existsSync(destination))throw Error('Đã có bản lưu.');
 const res=await fetch(hub+'/_admin/export',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({path:destination,initiatedBy:'emulators:export'})});
 if(!res.ok||!['firebase-export-metadata.json','auth_export','firestore_export','storage_export'].every(s=>fs.existsSync(path.join(destination,s)))) throw Error('Không thể xác minh bản lưu.');
 console.log('Đã sao lưu dữ liệu trên laptop. Giữ riêng thư mục này.\n'+destination);
}
backup().catch(e=>{console.error('Hãy kiểm tra máy chủ TeamMate trên laptop.',e.message);process.exitCode=1;});