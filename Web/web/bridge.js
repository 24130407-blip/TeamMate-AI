'use strict';
window.tmPick = image => new Promise((resolve,reject)=>{
 const el = document.createElement('input');
 el.type='file';
 el.accept=(image?'':'.txt,.pdf,.docx,.xlsx,.csv,.pptx,')+'.jpg,.jpeg,.png,.webp';
 el.oncancel=()=>resolve(null);
 el.onchange=async()=>{
   const file=el.files[0];
   if (!file) return resolve(null);
   try{resolve({name:file.name,bytes:file.size>20971520?new Uint8Array(0):new Uint8Array(await file.arrayBuffer())});}
   catch(e){reject(e);}
 };
 el.click();
});
window.tmDownload=(action,data)=>{
 if(action==='link'){
  const url=new URL(data.url);
  if(['http:','https:'].includes(url.protocol)) window.open(url.href,'_blank','noopener,noreferrer');
  return;
 }
 const types={pdf:'application/pdf',png:'image/png',jpg:'image/jpeg',jpeg:'image/jpeg',webp:'image/webp',txt:'text/plain',m4a:'audio/mp4'};
 const mime=types[data.name.split('.').pop().toLowerCase()]||'application/octet-stream';
 const url=URL.createObjectURL(new Blob([new Uint8Array(data.bytes)],{type:mime}));
 const a=document.createElement('a'); a.href=url;
 if(action==='open'&&mime!=='application/octet-stream'){a.target='_blank';a.rel='noopener noreferrer';}
 else a.download=data.name;
 document.body.append(a); a.click(); a.remove();
 setTimeout(()=>URL.revokeObjectURL(url),120000);
};
const format=['audio/mp4;codecs=mp4a.40.2','audio/mp4'].find(t=>window.MediaRecorder?.isTypeSupported(t));
window.tmCanRecord=!!(navigator.mediaDevices && format);
let recorder, audio, pieces;
window.tmVoice=async (action,args)=>{
 if(action==='close'){
   if(recorder) {if(recorder.state==='recording') recorder.stop();recorder.stream.getTracks().forEach(t=>t.stop());recorder=null;}
   if(audio){audio.pause();URL.revokeObjectURL(audio.src);audio=null;}
 }
 if(action==='play'){
   audio=new Audio(URL.createObjectURL(new Blob([new Uint8Array(args.bytes)],{type:'audio/mp4'})));
   await audio.play();
   return Math.round((Number.isFinite(audio.duration)?audio.duration:60)*1000);
 }
 if(action==='start'){
   const stream=await navigator.mediaDevices.getUserMedia({audio:true});
   try {
    recorder=new MediaRecorder(stream,{mimeType:format}); pieces=[];
    recorder.ondataavailable=e=>pieces.push(e.data); recorder.start();
   }catch(e){stream.getTracks().forEach(t=>t.stop());throw e;}
 }
 if(action==='finish'){
   const r=recorder;
   await new Promise((resolve,reject)=>{r.onstop=resolve;r.onerror=reject;r.stop()});
   r.stream.getTracks().forEach(t=>t.stop());
   return new Uint8Array(await new Blob(pieces).arrayBuffer());
 }
 return null;
};
