// Shared import bounds and archive indexing. No archive files are written to disk.
export const MAX_IMPORT_PAGES=100;
export const MAX_SOURCE_BYTES=40*1024*1024;
export const MAX_ARCHIVE_ENTRY=16*1024*1024;
const MAX_ARCHIVE_ENTRIES=2000;
export type ArchiveEntry={name:string;size:number;compressed:number;method:number;offset:number;crc:number};
function fail(message="Unsupported or damaged ZIP archive."):never{throw Error(message);}
export function archiveEntries(bytes:Uint8Array):ArchiveEntry[]{
 if(bytes.length<22||bytes.length>MAX_SOURCE_BYTES)fail("Choose an archive of up to 40 MB.");
 const v=new DataView(bytes.buffer,bytes.byteOffset,bytes.byteLength);
 let end=-1;
 for(let i=bytes.length-22;i>=Math.max(0,bytes.length-65557);i--)if(v.getUint32(i,true)===0x06054b50&&i+22+v.getUint16(i+20,true)===bytes.length){end=i;break;}
 if(end<0)fail();
 if(v.getUint16(end+4,true)||v.getUint16(end+6,true))fail("Split ZIP archives are not supported.");
 const count=v.getUint16(end+10,true),length=v.getUint32(end+12,true),offset=v.getUint32(end+16,true);
 if(count===0||count>MAX_ARCHIVE_ENTRIES||count!==v.getUint16(end+8,true)||offset+length!==end)fail("Unsupported ZIP directory or too many entries.");
 const names=new Set<string>(),out:ArchiveEntry[]=[];let p=offset;
 for(let i=0;i<count;i++){
  if(p+46>end||v.getUint32(p,true)!==0x02014b50)fail();
  const flags=v.getUint16(p+8,true),method=v.getUint16(p+10,true),crc=v.getUint32(p+16,true),compressed=v.getUint32(p+20,true),size=v.getUint32(p+24,true),n=v.getUint16(p+28,true),extra=v.getUint16(p+30,true),comment=v.getUint16(p+32,true),local=v.getUint32(p+42,true);
  if(p+46+n+extra+comment>end||flags&1||v.getUint16(p+34,true)||![0,8].includes(method)||size===0xffffffff||compressed===0xffffffff||local>=offset)fail("Encrypted or unsupported ZIP entries.");
  const name=new TextDecoder("utf-8",{fatal:true}).decode(bytes.subarray(p+46,p+46+n));
  if(!name||name.startsWith("/")||name.includes("\\")||name.includes("\0")||name.split("/").some(x=>x===".."||x===".")||names.has(name))fail("Invalid or duplicate archive path.");
  names.add(name);p+=46+n+extra+comment;
  if(local+30>offset||v.getUint32(local,true)!==0x04034b50||v.getUint16(local+8,true)!==method)fail();
  const ln=v.getUint16(local+26,true),lx=v.getUint16(local+28,true),data=local+30+ln+lx;
  if(data+compressed>offset||new TextDecoder("utf-8",{fatal:true}).decode(bytes.subarray(local+30,local+30+ln))!==name)fail();
  if(!name.endsWith("/"))out.push({name,size,compressed,method,offset:data,crc});
 }
 if(p!==end)fail();
 return out;
}
export function crc32(bytes:Uint8Array){let crc=0xffffffff;for(const b of bytes){crc^=b;for(let i=0;i<8;i++)crc=(crc>>>1)^((crc&1)?0xedb88320:0);}return (crc^0xffffffff)>>>0;}
export async function archiveRead(bytes:Uint8Array,e:ArchiveEntry,limit=MAX_ARCHIVE_ENTRY):Promise<Uint8Array>{
 if(e.size>limit)fail("An archive entry exceeds the import size limit.");
 const compressed=bytes.slice(e.offset,e.offset+e.compressed);
 let output:Uint8Array;
 if(e.method===0){output=compressed;}else{
  const reader=new Blob([compressed]).stream().pipeThrough(new DecompressionStream("deflate-raw")).getReader();
  const chunks:Uint8Array[]=[];let total=0;
  try{for(;;){const r=await reader.read();if(r.done)break;total+=r.value.byteLength;if(total>limit||total>e.size){await reader.cancel();fail("Archive expanded beyond its declared size.");}chunks.push(r.value);}}
  finally{reader.releaseLock();}
  output=new Uint8Array(total);let p=0;for(const chunk of chunks){output.set(chunk,p);p+=chunk.length;}
 }
 if(output.length!==e.size||crc32(output)!==e.crc)fail("Archive entry checksum failed.");
 return output;
}
export function naturalPageOrder(names:string[]){return [...names].sort((a,b)=>a.localeCompare(b,"en",{numeric:true,sensitivity:"base"})||a.localeCompare(b));}
export function textPages(text:string):string[]{
 const clean=text.replace(/\r\n?/g,"\n").trim();
 if(!clean||clean.includes("\0"))return [];
 const pages:string[]=[];let remaining=clean;
 while(remaining.length>50000){let cut=remaining.lastIndexOf("\n",50000);if(cut<25000)cut=remaining.lastIndexOf(" ",50000);if(cut<25000)cut=50000;if(/[\uD800-\uDBFF]/.test(remaining[cut-1]))cut--;pages.push(remaining.slice(0,cut).trim());remaining=remaining.slice(cut).trimStart();if(pages.length>=MAX_IMPORT_PAGES)fail("Document exceeds 100 imported pages. Split it into smaller files.");}
 if(remaining)pages.push(remaining);return pages;
}
export function epubPath(base:string,href:string){
 if(!href||/^[a-z][a-z0-9+.-]*:|^\/|\\|[?#]/i.test(href))fail("External or unsupported EPUB resource.");
 const parts=base.split("/").slice(0,-1);
 for(const raw of href.split("/")){const x=decodeURIComponent(raw);if(x.includes("/")||x.includes("\\")||x.includes("\0"))fail("Invalid EPUB resource path.");if(x===".."){if(!parts.length)fail("EPUB path escapes archive.");parts.pop();}else if(x&&x!==".")parts.push(x);}
 return parts.join("/");
}
