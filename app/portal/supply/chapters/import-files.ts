"use client";
import {archiveEntries,archiveRead,naturalPageOrder,textPages,epubPath,MAX_IMPORT_PAGES,MAX_SOURCE_BYTES,MAX_ARCHIVE_ENTRY} from "@/lib/portal/manuscript-import";
import {prepareImage} from "./prepare-image";
export type ImportedPage={label:string;image?:File;body?:string};
export type ImportKind="pdf"|"epub"|"cbz"|"images"|"txt";
const maxText=2_000_000;
function checked(pages:ImportedPage[]){if(!pages.length)throw Error("No usable pages were found.");if(pages.length>MAX_IMPORT_PAGES)throw Error("Import up to 100 pages at a time. Split the source file first.");if(pages.reduce((n,p)=>n+(p.body?.length??0),0)>maxText)throw Error("Document has more than two million characters. Split the file first.");return pages;}
function xml(bytes:Uint8Array){
 const str=new TextDecoder("utf-8",{fatal:true}).decode(bytes);
 // External entities and declarations are never resolved. Parse XML in an inert document, never mount markup.
 if(/<!DOCTYPE|<!ENTITY/i.test(str))throw Error("EPUB XML declarations are not supported.");
 const doc=new DOMParser().parseFromString(str,"application/xml");if(doc.getElementsByTagName("parsererror").length)throw Error("Invalid EPUB XML.");return doc;
}
const elements=(root:Document|Element,name:string)=>Array.from(root.getElementsByTagNameNS("*",name));
function plainText(body:Element){const out:string[]=[];const blocks=new Set(["p","div","section","article","h1","h2","h3","h4","h5","h6","li","br","blockquote","pre","tr"]);const skip=new Set(["script","style","svg","math","iframe","object","audio","video","nav"]);
 const walk=(node:Node,depth:number)=>{if(depth>100)throw Error("EPUB markup is too deeply nested.");if(node.nodeType===3){out.push(node.nodeValue??"");return;}if(node.nodeType!==1)return;const e=node as Element,tag=e.localName.toLowerCase();if(skip.has(tag))return;if(blocks.has(tag))out.push("\n");for(const child of Array.from(e.childNodes))walk(child,depth+1);if(blocks.has(tag))out.push("\n");};walk(body,0);return out.join("").replace(/[ \t]+/g," ").replace(/ *\n */g,"\n").replace(/\n{3,}/g,"\n\n").trim();}
async function importEpub(file:File,progress:(n:number,total:number)=>void){
 const bytes=new Uint8Array(await file.arrayBuffer()),list=archiveEntries(bytes),map=new Map(list.map(e=>[e.name,e]));
 const read=async(name:string,limit=4*1024*1024)=>{const e=map.get(name);if(!e)throw Error("Missing EPUB resource: "+name);return archiveRead(bytes,e,limit);};
 if(map.has("META-INF/encryption.xml"))throw Error("Encrypted EPUBs are not supported. Use an unencrypted source file.");
 const root=xml(await read("META-INF/container.xml")),opf=elements(root,"rootfile")[0]?.getAttribute("full-path");if(!opf||!map.has(opf))throw Error("EPUB package could not be located.");
 const book=xml(await read(opf)),manifest=elements(book,"manifest")[0],spine=elements(book,"spine")[0];if(!manifest||!spine)throw Error("EPUB has no reading order.");
 const items=new Map(elements(manifest,"item").map(e=>[e.getAttribute("id"),e]));
 const order=elements(spine,"itemref").filter(e=>e.getAttribute("linear")!=="no");if(!order.length||order.length>100)throw Error("Import an EPUB with up to 100 reading-order sections.");
 const pages:ImportedPage[]=[];let skipped=0,characters=0,expanded=0;
 for(let i=0;i<order.length;i++){progress(i+1,order.length);const entry=items.get(order[i].getAttribute("idref"));const href=entry?.getAttribute("href"),type=entry?.getAttribute("media-type");if(!href||type!=="application/xhtml+xml")throw Error("EPUB contains unsupported non-XHTML reading content.");const name=epubPath(opf,href);const raw=await read(name);expanded+=raw.length;if(expanded>16*1024*1024)throw Error("EPUB expands beyond the import limit.");const doc=xml(raw),body=elements(doc,"body")[0];if(!body)throw Error("EPUB content has no body.");const text=plainText(body);if(!text){skipped++;continue;}characters+=text.length;if(characters>maxText)throw Error("EPUB exceeds the text import limit.");for(const [j,part] of textPages(text).entries())pages.push({label:"EPUB section "+(i+1)+(j?" · part "+(j+1):""),body:part});checked(pages);}
 return {pages:checked(pages),note:"EPUB reading order preserved. Text only; styling, illustrations and interactive content are not imported."+(skipped?" "+skipped+" section(s) contained no text and were skipped.":"")};
}
async function pdf(file:File,kind:"MANGA"|"LIGHT_NOVEL",progress:(n:number,total:number)=>void){
 const lib=await import("pdfjs-dist");
 lib.GlobalWorkerOptions.workerSrc="/pdf-import/build/pdf.worker.mjs";
 Object.assign(lib.GlobalWorkerOptions,{rendererSrc:"/pdf-import/build/pdf.renderer.mjs"});
 const task=lib.getDocument({data:new Uint8Array(await file.arrayBuffer()),isEvalSupported:false,enableXfa:false,cMapUrl:location.origin+"/pdf-import/cmaps/",cMapPacked:true,standardFontDataUrl:location.origin+"/pdf-import/standard_fonts/",wasmUrl:location.origin+"/pdf-import/wasm/",maxImageSize:16000000,stopAtErrors:true});
 try{
  const doc=await task.promise;
  if(doc.numPages<1||doc.numPages>MAX_IMPORT_PAGES)throw Error("Choose a PDF of up to 100 pages.");
  const pages:ImportedPage[]=[];let blank=0,characters=0;
  for(let n=1;n<=doc.numPages;n++){
   progress(n,doc.numPages);const p=await doc.getPage(n);
   try{if(kind==="MANGA"){
    const original=p.getViewport({scale:1}),scale=Math.min(3,2400/Math.max(original.width,original.height));const viewport=p.getViewport({scale});const canvas=document.createElement("canvas");canvas.width=Math.max(1,Math.floor(viewport.width));canvas.height=Math.max(1,Math.floor(viewport.height));
    try{await p.render({canvas,viewport}).promise;const blob=await new Promise<Blob|null>(resolve=>canvas.toBlob(resolve,"image/webp",.93));if(!blob)throw Error("PDF page could not be rendered.");const prepared=await prepareImage(new File([blob],"page-"+n+".webp",{type:"image/webp"}));pages.push({label:"PDF page "+n,image:prepared.file});}finally{canvas.width=canvas.height=1;}
   }else{
    const content=await p.getTextContent();const text=content.items.map(x=>"str" in x?x.str+(x.hasEOL?"\n":" "):"").join("").trim();if(!text){blank++;continue;}characters+=text.length;if(characters>maxText)throw Error("PDF exceeds the text import limit.");for(const [j,part] of textPages(text).entries())pages.push({label:"PDF page "+n+(j?" · part "+(j+1):""),body:part});
   }}finally{p.cleanup();}
   if(pages.length>MAX_IMPORT_PAGES)throw Error("PDF exceeds 100 imported pages.");
  }
  return {pages:checked(pages),note:kind==="MANGA"?"PDF pages converted to images in source order. Review image quality before saving.":"Text extracted in PDF page order. Layout and illustrations are not preserved; review reading order."+(blank?" "+blank+" page(s) had no extractable text and were skipped.":"")};
 }finally{await task.destroy();}
}
export async function importFiles(kind:"MANGA"|"LIGHT_NOVEL",source:ImportKind,files:File[],progress:(n:number,total:number)=>void){
 if(!files.length||files.reduce((n,f)=>n+f.size,0)>MAX_SOURCE_BYTES||files.some(f=>!f.size))throw Error("Choose non-empty source files totaling up to 40 MB.");
 if(source==="pdf"&&files.length===1&&files[0].name.toLowerCase().endsWith(".pdf"))return pdf(files[0],kind,progress);
 if(source==="epub"&&kind==="LIGHT_NOVEL"&&files.length===1&&files[0].name.toLowerCase().endsWith(".epub"))return importEpub(files[0],progress);
 if(source==="txt"&&kind==="LIGHT_NOVEL"&&files.length===1&&files[0].name.toLowerCase().endsWith(".txt")){
  if(files[0].size>4*1024*1024)throw Error("Choose a UTF-8 text file up to 4 MB.");const text=new TextDecoder("utf-8",{fatal:true}).decode(await files[0].arrayBuffer());return {pages:checked(textPages(text).map((body,i)=>({label:"Text part "+(i+1),body}))),note:"Plain text imported. Long text is split into reader-compatible pages."};
 }
 if(kind==="MANGA"&&(source==="cbz"||source==="images")){
  const pages:ImportedPage[]=[];
  if(source==="cbz"){
   if(files.length!==1||!/\.(cbz|zip)$/i.test(files[0].name))throw Error("Choose a CBZ or ZIP archive.");
   const bytes=new Uint8Array(await files[0].arrayBuffer()),entries=archiveEntries(bytes).filter(e=>!e.name.startsWith("__MACOSX/")&&/\.(png|jpe?g|webp)$/i.test(e.name));
   if(entries.length>MAX_IMPORT_PAGES||entries.reduce((n,e)=>n+e.size,0)>80*1024*1024)throw Error("Comic archive exceeds 100 pages or 80 MB expanded.");
   const map=new Map(entries.map(e=>[e.name,e]));const names=naturalPageOrder(entries.map(e=>e.name));
   for(const [i,name] of names.entries()){progress(i+1,names.length);const raw=await archiveRead(bytes,map.get(name)!,MAX_ARCHIVE_ENTRY);const image=(await prepareImage(new File([raw.slice().buffer],name.split("/").pop()!))).file;pages.push({label:name,image});}
  }else{
   if(files.length>MAX_IMPORT_PAGES)throw Error("Choose up to 100 images.");
   const ordered=[...files].sort((a,b)=>a.name.localeCompare(b.name,"en",{numeric:true,sensitivity:"base"})||a.name.localeCompare(b.name));for(const [i,file] of ordered.entries()){progress(i+1,ordered.length);pages.push({label:file.name,image:(await prepareImage(file)).file});}
  }
  return {pages:checked(pages),note:"Images are ordered by filename (natural numeric order). Review the order and quality before saving."};
 }
 throw Error("Choose a supported source file for this type of work.");
}
