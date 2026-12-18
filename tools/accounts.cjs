'use strict';
// This file contains no passwords. New demo passwords belong only to the extracted copy.
const fs = require('node:fs'), path = require('node:path');
const {randomBytes} = require('node:crypto');
const root = path.resolve(__dirname,'..');
const dir = path.join(root,'.local');
const file = path.join(dir,'accounts.json');
const original=['bao','linh','hiep','uyen'].map(alias=>({email:alias+'@teammate.test'}));
function accounts(){
 if (!fs.existsSync(file)){
  fs.mkdirSync(dir,{recursive:true});
  const values = Object.fromEntries(original.map(u=>[u.email,randomBytes(12).toString('base64url')]));
  fs.writeFileSync(file,JSON.stringify(values,null,2)+'\n',{flag:'wx',mode:0o600});
 }
 return JSON.parse(fs.readFileSync(file,'utf8'));
}
function accountPassword(alias){
 const email=alias+'@teammate.test';
 const password=accounts()[email];
 if(!password)throw Error('Thiếu tài khoản demo trong .local/accounts.json');
 return password;
}
module.exports={accounts,accountPassword,original};
