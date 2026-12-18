'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {pdf,zip}=require('./integration/samples');
const {extract}=require('./reader');
const {validateFile}=require('./attachments');
test('PDF reads the text layer and rejects an unreadable file',async()=>{
  assert.match(await extract(pdf(),'pdf'),/TeamMate audit/);
  assert.equal(await extract(Buffer.from('%PDF-bad'),'pdf'),'');
});
test('DOCX only reads document XML and preserves Vietnamese',async()=>{
  const doc=zip('word/document.xml','<w:document><w:p><w:t>Bảo &amp; Hiệp</w:t></w:p></w:document>');
  assert.equal(await extract(doc,'docx'),'Bảo & Hiệp');
  assert.equal(await extract(zip('word/settings.xml','<w:t>private</w:t>'),'docx'),'');
});
test('M4A requires a sound track and blocks renamed video',()=>{
  const audio=Buffer.from('0000ftypM4A mdatmoovsounmp4a');
  assert.equal(validateFile('voice.m4a',audio),'audio/mp4');
  assert.equal(validateFile('voice.m4a',Buffer.from('text')),null);
  assert.equal(validateFile('voice.m4a',Buffer.concat([audio,Buffer.from('vide')])),null);
});
