import {createHash} from "node:crypto";
export type PreviewQuery={item:string;revision:number;delivery:string;page:number;manifest:string};
export type PreviewPage={title:string;kind:"LIGHT_NOVEL"|"MANGA";chapter:number;pages:number;page:number;body:string|null;image_key:string|null;checksum:string;manifest:string};
const uuid=(v:unknown):v is string=>typeof v==="string"&&/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(v);
const digest=(v:unknown):v is string=>typeof v==="string"&&/^[a-f0-9]{64}$/.test(v);
const integer=(v:unknown,max:number)=>typeof v==="string"&&/^\d{1,10}$/.test(v)&&Number(v)>=1&&Number(v)<=max?Number(v):null;
export function previewQuery(q:Record<string,unknown>):PreviewQuery|null{
 const revision=integer(q.revision,2147483647),page=integer(q.page,1000);
 return uuid(q.item)&&uuid(q.delivery)&&digest(q.manifest)&&revision!==null&&page!==null?{item:q.item,revision,delivery:q.delivery,page,manifest:q.manifest}:null;
}
export function reviewPage(raw:unknown,q:PreviewQuery):PreviewPage|null{
 if(!raw||typeof raw!=="object"||Array.isArray(raw))return null;
 const r=raw as PreviewPage;
 if(typeof r.title!=="string"||!r.title.trim()||r.title.length>500||!Number.isSafeInteger(r.chapter)||r.chapter<1||!Number.isSafeInteger(r.pages)||r.pages<1||r.pages>1000||r.page!==q.page||r.page>r.pages||r.manifest!==q.manifest||!digest(r.checksum))return null;
 if(r.kind==="LIGHT_NOVEL"){
  return typeof r.body==="string"&&r.body.trim().length>0&&r.body.length<=50000&&r.image_key===null&&createHash("sha256").update(r.body,"utf8").digest("hex")===r.checksum?r:null;
 }
 if(r.kind!=="MANGA"||r.body!==null||typeof r.image_key!=="string"||!r.image_key.startsWith(q.delivery+"/"))return null;
 const filename=r.image_key.slice(q.delivery.length+1);
 return filename.endsWith(".webp")&&uuid(filename.slice(0,-5))?r:null;
}
export function reviewImage(bytes:Uint8Array,checksum:string):boolean{
 return digest(checksum)&&bytes.byteLength>=12&&bytes.byteLength<=8*1024*1024&&Buffer.from(bytes.subarray(0,4)).toString("ascii")==="RIFF"&&Buffer.from(bytes.subarray(8,12)).toString("ascii")==="WEBP"&&createHash("sha256").update(bytes).digest("hex")===checksum;
}
export function previewHref(q:PreviewQuery,image=false):string{
 return "/admin/supply-work/chapter-preview"+(image?"/image":"")+"?"+new URLSearchParams({item:q.item,revision:String(q.revision),delivery:q.delivery,page:String(q.page),manifest:q.manifest});
}
