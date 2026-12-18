'use strict';
const {crc32}=require('node:zlib');
function zip(file,content){
  const name=Buffer.from(file),text=Buffer.from(content);
  const local=Buffer.alloc(30),central=Buffer.alloc(46),end=Buffer.alloc(22);
  local.writeUInt32LE(0x04034b50);
  local.writeUInt16LE(20,4);
  local.writeUInt32LE(crc32(text),14);
  local.writeUInt32LE(text.length,18);
  local.writeUInt32LE(text.length,22);
  local.writeUInt16LE(name.length,26);
  central.writeUInt32LE(0x02014b50);central.writeUInt16LE(20,4);
  local.copy(central,6,4,30);
  end.writeUInt32LE(0x06054b50);
  end.writeUInt16LE(1,8);end.writeUInt16LE(1,10);
  end.writeUInt32LE(central.length+name.length,12);end.writeUInt32LE(local.length+name.length+text.length,16);
  return Buffer.concat([local,name,text,central,name,end]);
}
function pdf(){
  const stream='BT /F1 14 Tf 30 100 Td (TeamMate audit) Tj ET';
  const parts=['<</Type/Catalog/Pages 2 0 R>>','<</Type/Pages/Kids[3 0 R]/Count 1>>',
    '<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]/Resources<</Font<</F1 4 0 R>>>>/Contents 5 0 R>>',
    '<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>','<</Length '+stream.length+'>>\nstream\n'+stream+'\nendstream'];
  let result='%PDF-1.4\n',xref='xref\n0 6\n0000000000 65535 f \n';
  for(const [i,part] of parts.entries()){
    xref+=String(result.length).padStart(10,'0')+' 00000 n \n';
    result+=(i+1)+' 0 obj\n'+part+'\nendobj\n';
  }
  return Buffer.from(result+xref+'trailer\n<</Size 6/Root 1 0 R>>\nstartxref\n'+result.length+'\n%%EOF');
}
// A small OOXML fixture with a content types manifest, relationships and a Vietnamese paragraph.
const docx=()=>Buffer.from('UEsDBBQAAAAIADefjl19ii0nsQAAANkAAAARAAAAd29yZC9kb2N1bWVudC54bWxFz7ENwjAQBdBVTgwQIwoKK2QDOhZwHJNY5GzLvpBQU1NQITqo2CEpKGARb4IMBc37zel/Xd7zysoOlSEYsDWB96tZQ+Q4Y0E2CkXIrFNmwHZrPQoKmfU1662vnLdShaBNjS1bzOdLhkKbWZH3vLTVIaVL+AQVGyVwLUjBTsfpiEBeQBmnK7RxOknYv25Qvu4WZIJ0HJ8G3ud0gHG6aKAujg+T5SyVJf1X9/U3yP7PFB9QSwMEFAAAAAgAN5+OXXQknFO/AAAAPgEAABMAAABbQ29udGVudF9UeXBlc10ueG1slZAxTsRADEWvEk2LdryioEBJGqAFCi5gTZxkxNgejb1LuD3KAlvQUfv9/77cv31Wsm7jIjaE1b3eA1haidGiVpKNy6yN0S1qW6BieseF4PZ4vIOk4iR+8L0jjP0jzXgq3j1tTmJZZQiNioXu4RvcXUPAWktO6FkFzjL9sRx+DLFRuTC25mo3G5cAY/9yptbyRN0rNn9GpiHAh7YJJk0nJvG4g//y6TznRNf83labJjLLsnCJ1wtjlt8dcHnb+AVQSwMEFAAAAAgAN5+OXWF7L0OKAAAA8gAAAAsAAABfcmVscy8ucmVsc43PMQ4CIRAF0KuQOcDOamFhgMpmW7MXIDC7EIEhgHG9vY3Faixsf37ez5dXiqYHzs2H0sSWYm4KfO/ljNisp2TawIXyluLCNZneBq4rFmNvZiU8juMJ694ALfemmJyCOrkDiPlZ6B+blyVYurC9J8r9x8RXA8Rs6kpdwYOrQ/eOhy1FQC3x46J+AVBLAQIUABQAAAAIADefjl19ii0nsQAAANkAAAARAAAAAAAAAAAAAAAAAAAAAAB3b3JkL2RvY3VtZW50LnhtbFBLAQIUABQAAAAIADefjl10JJxTvwAAAD4BAAATAAAAAAAAAAAAAAAAAOAAAABbQ29udGVudF9UeXBlc10ueG1sUEsBAhQAFAAAAAgAN5+OXWF7L0OKAAAA8gAAAAsAAAAAAAAAAAAAAAAA0AEAAF9yZWxzLy5yZWxzUEsFBgAAAAADAAMAuQAAAIMCAAAAAA==','base64');
module.exports={pdf,zip,docx};
