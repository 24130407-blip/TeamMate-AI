'use strict';
// Untrusted files are parsed outside the Functions thread. Only text is returned.
const {Worker,isMainThread,parentPort,workerData}=require('node:worker_threads');
const maxText=6500;
const maxXml=4*1024*1024;
function wordXml(bytes){
  const zip=require('yauzl');
  return new Promise((resolve,reject)=>{
    zip.fromBuffer(bytes,{lazyEntries:true,validateEntrySizes:true},(err,file)=>{
      if(err)return reject(err);
      let count=0;
      const fail=e=>{file.close();reject(e);};
      file.on('error',reject).on('end',()=>reject(Error('Missing DOCX text')));
      file.on('entry',entry=>{
        if(++count>1500)return fail(Error('Many entries'));
        if(entry.fileName!=='word/document.xml')return file.readEntry();
        if(entry.uncompressedSize>maxXml||entry.isEncrypted())return fail(Error('Unsupported document'));
        file.openReadStream(entry,(error,stream)=>{
          if(error)return fail(error);
          const chunks=[];let size=0;
          stream.on('error',fail).on('data',chunk=>{
            size+=chunk.length;
            if(size>maxXml)return stream.destroy(Error('Large document'));
            chunks.push(chunk);
          }).on('end',()=>{file.close();resolve(Buffer.concat(chunks).toString('utf8'));});
        });
      });
      file.readEntry();
    });
  });
}
async function readText(bytes,ext){
  if(ext==='docx'){
    const xml=await wordXml(bytes);
    if(/<!DOCTYPE|<!ENTITY/i.test(xml))throw Error('Invalid DOCX');
    const parts=[];let length=0;
    for(const token of xml.matchAll(/<w:t(?:\s[^>]*)?>([^<]*)<\/w:t>|<\/w:p>|<w:(?:tab|br)\b[^>]*>/g)){
      const value=token[1]??' ';
      parts.push(value); length+=value.length;
      if(length>maxText)break;
    }
    return parts.join('').replace(/&lt;/g,'<').replace(/&gt;/g,'>').replace(/&quot;/g,'"').replace(/&apos;/g,"'").replace(/&amp;/g,'&');
  }
  if(ext==='pdf'){
    const pdf=await import('pdfjs-dist/legacy/build/pdf.mjs');
    const job=pdf.getDocument({data:Uint8Array.from(bytes),isEvalSupported:false,disableFontFace:true,disableAutoFetch:true,useSystemFonts:false,verbosity:0});
    try{
      const document=await job.promise;
      let result='';
      for(let page=1;page<=Math.min(16,document.numPages)&&result.length<=maxText;page++){
        const item=await document.getPage(page);
        const content=await item.getTextContent();
        result+=content.items.map(i=>i.str||'').join(' ')+'\n';
        item.cleanup();
      }
      return result;
    }finally{await job.destroy();}
  }
  if(['txt','csv'].includes(ext))return bytes.subarray(0,26000).toString('utf8');
  throw Error('Unsupported format');
}
if(!isMainThread&&workerData?.reader===true){
  readText(Buffer.from(workerData.bytes),workerData.ext).then(text=>parentPort.postMessage(text.replace(/\s+/g,' ').trim().slice(0,maxText))).catch(()=>parentPort.postMessage(''));
}
exports.extract=(bytes,ext)=>['txt','csv'].includes(ext)?readText(bytes,ext):new Promise((resolve,reject)=>{
  const worker=new Worker(__filename,{execArgv:[],workerData:{reader:true,bytes,ext},resourceLimits:{maxOldGenerationSizeMb:192}});
  const timer=setTimeout(()=>{worker.terminate();reject(Error('Timeout'));},16000);
  worker.once('message',value=>{clearTimeout(timer);worker.terminate();resolve(value);});
  worker.once('error',err=>{clearTimeout(timer);reject(err);});
  worker.once('exit',()=>{clearTimeout(timer);reject(Error('Stopped'));});
});