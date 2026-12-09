"use server";
import { createHash, randomUUID } from "node:crypto";
import sharp from "sharp";
import { redirect } from "next/navigation";
import { requireSupplierPortal } from "@/lib/auth/authorization";
import { createAdminClient } from "@/lib/supabase/admin";
import { optionalId, integer } from "@/lib/portal/supply-model";
export async function stagePage(form:FormData) {
  const {user}=await requireSupplierPortal(true);
  const item=optionalId(form.get("item"));
  const delivery=optionalId(form.get("delivery"));
  const page=Number(form.get("page"));
  const db=createAdminClient();
  if(!item || !delivery || !db) redirect("/portal/supply");
  const back="/portal/supply?item="+item;
  const {data}=await db.rpc("supplier_chapter_deliveries",{p_actor:user.id,p_item:item});
  const permit=data?.find((p:{id:string})=>p.id===delivery);
  if(!permit || !Number.isInteger(page) || page<1 || page>permit.page_count || permit.received.includes(page)) redirect(back+"&asset=invalid");
  let body:string|null=null;
  let image:string|null=null;
  let bytes:Buffer;
  if(permit.kind==="MANGA"){
    const file=form.get("image");
    if(!(file instanceof File) || file.size===0 || file.size>768*1024) redirect(back+"&asset=invalid");
    try {
      const input=sharp(Buffer.from(await file.arrayBuffer()),{limitInputPixels:16000000,failOn:"warning"});
      const meta=await input.metadata();
      if(!["png","jpeg","webp"].includes(meta.format??"") || (meta.pages??1)>1) throw Error();
      bytes=await input.rotate().webp().toBuffer();
    } catch { redirect(back+"&asset=invalid"); }
    if(bytes.length>8*1024*1024) redirect(back+"&asset=invalid");
    image=delivery+"/"+randomUUID()+".webp";
    const stored=await db.storage.from("reading-pages").upload(image,bytes,{contentType:"image/webp",upsert:false});
    if(stored.error) redirect(back+"&asset=invalid");
  } else {
    const value=form.get("body");
    if(typeof value!=="string" || !value.trim() || value.length>50000) redirect(back+"&asset=invalid");
    body=value.trim(); bytes=Buffer.from(body);
  }
  const {data:ok,error}=await db.rpc("supplier_stage_page",{p_actor:user.id,p_item:item,p_delivery:delivery,p_page:page,p_body:body,p_image:image,p_checksum:createHash("sha256").update(bytes).digest("hex")});
  if(ok===false && image && !error) await db.storage.from("reading-pages").remove([image]);
  redirect(back+"&asset="+(ok===true?"saved":"invalid"));
}

export async function saveAuthorPage(form:FormData){
 const {user,account}=await requireSupplierPortal(true);
 if(account.account_type!=="creator")redirect("/portal/supply");
 const item=optionalId(form.get("item")),head=integer(form.get("head"),2147483647),volume=integer(form.get("volume"),10000),chapter=integer(form.get("chapter"),100),page=integer(form.get("pageNo"),1000);
 const db=createAdminClient();
 if(!item||!head||!volume||!chapter||!page||!db)redirect("/portal/supply");
 const back="/portal/supply?"+new URLSearchParams({item,section:"content",volume:String(volume),chapter:String(chapter),pageNo:String(page)});
 const op=form.get("op")==="remove"?"remove":"save";
 const expected=String(form.get("expected")??"")||null;
 if(expected&&!/^[a-f0-9]{64}$/.test(expected))redirect(back+"&draft=invalid");
 const r=await db.rpc("author_draft_workspace",{p_actor:user.id,p_item:item,p_volume:volume,p_chapter:chapter,p_page:page});
 const w=r.data;
 if(r.error)redirect(back+"&draft=load_error");
 if(!w?.editable||w.head!==head)redirect(back+"&draft=locked");
 if((w.selected?.checksum??null)!==expected)redirect(back+"&draft=changed");
 let body:string|null=null,image:string|null=null,checksum:string|null=null;
 if(op==="remove"){if(form.get("confirmRemove")!=="on"||!expected)redirect(back+"&draft=invalid");}
 else if(w.kind==="MANGA"){
  const file=form.get("image");if(!(file instanceof File)||file.size===0)redirect(back+"&draft=file_missing");if(file.size>768*1024)redirect(back+"&draft=file_size");
  let bytes:Buffer;try{const input=sharp(Buffer.from(await file.arrayBuffer()),{limitInputPixels:16000000,failOn:"warning"});const meta=await input.metadata();if(!["png","jpeg","webp"].includes(meta.format??"")||(meta.pages??1)>1)throw Error();bytes=await input.rotate().webp().toBuffer();}catch{redirect(back+"&draft=file_decode");}
  if(bytes.length>8*1024*1024)redirect(back+"&draft=file_size");
  image="author-drafts/"+item+"/"+randomUUID()+".webp";checksum=createHash("sha256").update(bytes).digest("hex");
  const up=await db.storage.from("reading-pages").upload(image,bytes,{contentType:"image/webp",upsert:false});if(up.error)redirect(back+"&draft=storage_error");
 }else if(w.kind==="LIGHT_NOVEL"){
  const v=form.get("body");if(typeof v!=="string"||!v.trim()||v.length>50000)redirect(back+"&draft=text_invalid");body=v.trim();checksum=createHash("sha256").update(body,"utf8").digest("hex");
 }else redirect(back+"&draft=invalid");
 const out=await db.rpc("author_draft_save",{p_actor:user.id,p_item:item,p_head:head,p_volume:volume,p_chapter:chapter,p_page:page,p_op:op,p_body:body,p_image:image,p_checksum:checksum,p_expected:expected});
 if(!out.error&&out.data?.result==="saved"){
  if(out.data.old_image&&out.data.old_image!==image)await db.storage.from("reading-pages").remove([out.data.old_image]);
  redirect(back+"&draft="+(op==="remove"?"removed":"saved"));
 }
 if(image&&!out.error)await db.storage.from("reading-pages").remove([image]);
 redirect(back+"&draft="+(out.error?"save_error":["changed","locked","limit"].includes(out.data?.result)?out.data.result:out.data?.result==="invalid"?"validation_error":"error"));
}

export async function deliverPreparedPages(form:FormData){
 const {user,account,db:owned}=await requireSupplierPortal(true);
 const item=optionalId(form.get("item")),delivery=optionalId(form.get("delivery")),revision=integer(form.get("revision"),2147483647);
 if(!item||!delivery||!revision||account.account_type!=="creator")redirect("/portal/supply");
 const back="/portal/supply?item="+item,db=createAdminClient();
 if(!db)redirect(back+"&prepared=error");
 const [s,d]=await Promise.all([owned.rpc("book_supplier_digital_status",{p_item:item,p_revision:revision}),db.rpc("supplier_chapter_deliveries",{p_actor:user.id,p_item:item})]);
 const permit=!d.error&&Array.isArray(d.data)?d.data.find((x:{id:string})=>x.id===delivery):null;
 const volume=s.data?.volume;
 if(s.error||s.data?.state!=="awaiting_pages"||!permit||!Number.isInteger(volume))redirect(back+"&prepared=error");
 const start=await db.rpc("author_draft_workspace",{p_actor:user.id,p_item:item,p_volume:volume,p_chapter:permit.unit_position,p_page:1});
 if(start.error||!Array.isArray(start.data?.pages)||start.data.head!==revision)redirect(back+"&prepared=error");
 const pending=(start.data.pages as number[]).filter(n=>n>=1&&n<=permit.page_count&&!permit.received.includes(n)).slice(0,10);
 let count=0;
 for(const n of pending){
  const r=await db.rpc("author_draft_workspace",{p_actor:user.id,p_item:item,p_volume:volume,p_chapter:permit.unit_position,p_page:n});
  const draft=r.data?.selected;if(r.error||!draft?.checksum||r.data?.head!==revision)break;
  let image:string|null=null;
  if(permit.kind==="MANGA"){
   if(!draft.image)break;const file=await db.storage.from("reading-pages").download(draft.image);if(file.error||!file.data)break;
   const bytes=Buffer.from(await file.data.arrayBuffer());if(bytes.length>8*1024*1024||createHash("sha256").update(bytes).digest("hex")!==draft.checksum)break;
   image=delivery+"/"+randomUUID()+".webp";const up=await db.storage.from("reading-pages").upload(image,bytes,{contentType:"image/webp",upsert:false});if(up.error)break;
  }
  const x=await db.rpc("author_draft_transfer",{p_actor:user.id,p_item:item,p_delivery:delivery,p_volume:volume,p_chapter:permit.unit_position,p_page:n,p_checksum:draft.checksum,p_image:image});
  if(x.data!==true||x.error){if(image&&!x.error)await db.storage.from("reading-pages").remove([image]);break;}count++;
 }
 redirect(back+"&prepared="+(count===0&&pending.length>0?"error":String(count)));
}

/** Append one imported page using existing owner/current-revision/empty-slot checks. Each request is bounded. */
export async function appendImportedPage(form:FormData):Promise<{status:string}>{
 const {user,account}=await requireSupplierPortal(true);
 const item=optionalId(form.get("item")),head=integer(form.get("head"),2147483647),volume=integer(form.get("volume"),10000),chapter=integer(form.get("chapter"),100),page=integer(form.get("pageNo"),1000),db=createAdminClient();
 if(account.account_type!=="creator"||!item||!head||!volume||!chapter||!page||!db)return {status:"unavailable"};
 const r=await db.rpc("author_draft_workspace",{p_actor:user.id,p_item:item,p_volume:volume,p_chapter:chapter,p_page:page});
 if(r.error)return {status:"unavailable"};const w=r.data;
 if(!w?.editable||w.head!==head)return {status:"locked"};
 if(w.selected)return {status:"occupied"};
 let body:string|null=null,image:string|null=null,bytes:Buffer;
 if(w.kind==="MANGA"){
  const file=form.get("image");if(!(file instanceof File)||!file.size||file.size>768*1024)return {status:"invalid"};
  try{const input=sharp(Buffer.from(await file.arrayBuffer()),{limitInputPixels:16000000,failOn:"warning"});const meta=await input.metadata();if(!["png","jpeg","webp"].includes(meta.format??"")||(meta.pages??1)>1)return {status:"invalid"};bytes=await input.rotate().webp().toBuffer();}catch{return {status:"invalid"};}
  if(bytes.length>8*1024*1024)return {status:"invalid"};image="author-drafts/"+item+"/"+randomUUID()+".webp";
  const up=await db.storage.from("reading-pages").upload(image,bytes,{contentType:"image/webp",upsert:false});if(up.error)return {status:"storage"};
 }else if(w.kind==="LIGHT_NOVEL"){
  const value=form.get("body");if(typeof value!=="string"||!value.trim()||value.length>50000||value.includes("\u0000"))return {status:"invalid"};body=value.trim();bytes=Buffer.from(body,"utf8");
 }else return {status:"invalid"};
 const out=await db.rpc("author_draft_save",{p_actor:user.id,p_item:item,p_head:head,p_volume:volume,p_chapter:chapter,p_page:page,p_op:"save",p_body:body,p_image:image,p_checksum:createHash("sha256").update(bytes).digest("hex"),p_expected:null});
 if(out.error)return {status:"uncertain"};
 if(out.data?.result==="saved")return {status:"saved"};
 if(image)await db.storage.from("reading-pages").remove([image]);
 return {status:out.data?.result==="changed"?"occupied":out.data?.result==="locked"?"locked":out.data?.result==="limit"?"limit":"invalid"};
}
