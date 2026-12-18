const {onRequest} = require('firebase-functions/v2/https');
const {getAuth} = require('firebase-admin/auth');
const max = 20 * 1024 * 1024;
const mimes = {m4a:'audio/mp4',jpg:'image/jpeg',jpeg:'image/jpeg',png:'image/png',webp:'image/webp',pdf:'application/pdf',
  txt:'text/plain',csv:'text/csv',docx:'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  xlsx:'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  pptx:'application/vnd.openxmlformats-officedocument.presentationml.presentation'};
function validateFile(name, bytes) {
  const ext = name.split('.').at(-1).toLowerCase();
  if (!bytes.length || bytes.length>max || !name.includes('.') || !Object.hasOwn(mimes,ext)) return null;
  const hex = bytes.subarray(0,12).toString('hex');
  if (ext==='m4a' && (bytes.toString('ascii',4,8)!=='ftyp'||!bytes.includes('soun')||!bytes.includes('mdat')||!bytes.includes('moov')||!bytes.includes('mp4a')||bytes.includes('vide')))return null;
  if (['jpg','jpeg'].includes(ext) && !hex.startsWith('ffd8ff')) return null;
  if (ext==='png' && !hex.startsWith('89504e470d0a1a0a')) return null;
  if (ext==='webp' && (!hex.startsWith('52494646') || !hex.endsWith('57454250'))) return null;
  if (ext==='pdf' && !bytes.subarray(0,5).equals(Buffer.from('%PDF-'))) return null;
  if (['csv','txt'].includes(ext)) {
    if (bytes.includes(0)) return null;
    try { new TextDecoder('utf-8',{fatal:true}).decode(bytes); } catch { return null; }
  }
  const part = {docx:'word/document.xml',xlsx:'xl/workbook.xml',pptx:'ppt/presentation.xml'}[ext];
  if (part && (!hex.startsWith('504b0304') || !bytes.includes('[Content_Types].xml') ||
      !bytes.includes(part) || bytes.includes('vbaProject.bin'))) return null;
  return mimes[ext];
}

function setup({scope,db,read,access,projectAccess,projectScope,taskAccess,id,chatBucket,chatAuthor,now,signal,fail,deny,required,optional,hash}) {
  async function check(tx,team,uid,meta) {
    const leader=await access(tx,team,uid);
    if(meta.projectId) {
      const refs=projectScope(team,meta.projectId);
      await projectAccess(tx,team,refs,uid);
      if(meta.taskId) taskAccess(await read(tx,refs.tasks.doc(id(meta.taskId))),leader,uid);
    } else if(meta.taskId) deny();
    if(meta.use==='report' && !meta.reportId && meta.authorId!==uid) deny();
  }
  async function publish(input,uid) {
    const team=scope(input.teamId);
    const upload=id(input.uploadId);
    const fileId=hash(uid+'/'+upload);
    const fileRef=team.team.collection('attachments').doc(fileId);
    const use=input.use || 'chat';
    if(!['chat','task','report','project'].includes(use)) deny();
    const meta={use,authorId:uid,projectId:use==='chat'?'':id(input.projectId),
      taskId:['task','report'].includes(use)?id(input.taskId):''};
    const previous=await db.runTransaction(async tx=>{
      await check(tx,team,uid,meta);
      return tx.get(fileRef);
    });
    if(previous.exists) return {id:fileId};
    const fileName=required(input.name,180).replace(/[\\/:*?"<>|\x00-\x1f\x7f\u202a-\u202e]/g,'_');
    const caption=optional(input.caption,1000);
    const stage=chatBucket().file('incoming/'+uid+'/'+upload);
    const [info]=await stage.getMetadata();
    if (!Number(info.size) || Number(info.size)>max) fail('invalid-argument','Dung lượng tệp phải từ 1 byte đến 20 MB.');
    const [content]=await stage.download();
    const mime=validateFile(fileName,content);
    if(!mime) fail('invalid-argument','Tệp không đúng định dạng hoặc không được hỗ trợ.');
    const storagePath='shared/'+team.team.id+'/'+fileId;
    const target=chatBucket().file(storagePath);
    // Never preserve a client-supplied download token or custom metadata.
    try {
      await target.save(content,{contentType:'application/octet-stream',resumable:false,preconditionOpts:{ifGenerationMatch:0}});
    } catch(e) {
      if(Number(e.code)!==412) throw e;
      const [stored]=await target.getMetadata();
      if(stored.md5Hash!==info.md5Hash) fail('already-exists','Chọn lại tệp để gửi.');
    }
    await db.runTransaction(async tx=>{
      await check(tx,team,uid,meta);
      if((await tx.get(fileRef)).exists) return;
      const author=await chatAuthor(tx,uid);
      const data={...meta,author,fileName,bytes:content.length,mime,caption,storagePath,createdAt:now()};
      tx.create(fileRef,data);
      if(use==='chat') tx.create(team.messages.doc(fileId),{...data,kind:mime.startsWith('image/')?'image':'file',fileId});
      if(use!=='report') signal(tx,team);
    });
    await stage.delete({ignoreNotFound:true}).catch(()=>{});
    return {id:fileId};
  }
  const download=onRequest({timeoutSeconds:60},async(req,res)=>{
    try {
      if(req.method!=='GET') return res.status(405).end();
      const {uid}=await getAuth().verifyIdToken((req.headers.authorization||'').replace(/^Bearer /,''));
      const team=scope(req.query.teamId);
      const file=await db.runTransaction(async tx=>{
        const item=await read(tx,team.team.collection('attachments').doc(id(req.query.fileId)));
        await check(tx,team,uid,item);
        if(item.use==='chat'){
          const message=await read(tx,team.messages.doc(item.id));
          if(message.deletedAt || message.fileId!==item.id) deny();
        }
        return item;
      });
      res.set({'Cache-Control':'private, no-store','Content-Type':'application/octet-stream',
        'Content-Disposition':'attachment','X-Content-Type-Options':'nosniff'});
      chatBucket().file(file.storagePath).createReadStream().on('error',()=>res.destroy()).pipe(res);
    } catch { res.status(403).end(); }
  });
  return {publish,download,check};
}
module.exports={setup,validateFile};
