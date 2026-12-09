"use server";
import {redirect} from "next/navigation";
import {requireAdmin} from "@/lib/auth/authorization";
import {createClient} from "@/lib/supabase/server";
import {optionalId,integer} from "@/lib/portal/supply-model";
import {pageCounts,manilaDateTime} from "@/lib/portal/digital-workflow";
export async function saveDigitalWorkflow(f:FormData){
 await requireAdmin();
 const s=(k:string)=>String(f.get(k)??"").trim();
 const item=optionalId(f.get("item")),revision=integer(f.get("revision"),2147483647);
 if(!item||!revision)redirect("/admin/supply-work");
 const back="/admin/supply-work?"+new URLSearchParams({item,version:String(revision)});
 const fail=()=>redirect(back+"&workflow=error");
 if(s("confirmed")!=="yes")fail();
 const db=await createClient();
 let result;
 if(s("op")==="open"){
  const pages=pageCounts(s("pages")),until=manilaDateTime(s("expires")),volume=integer(f.get("volume"),10000);
  if(!pages||!until||!volume)fail();
  result=await db.rpc("book_open_digital_delivery",{p_item:item,p_revision:revision,p_volume:volume,p_work:s("work"),p_pages:pages,p_permission:s("permission"),p_until:until});
 }else if(s("op")==="review"){
  const publisher=optionalId(f.get("publisher")),agreement=optionalId(f.get("agreement"));
  if(!agreement||!publisher||!/^[a-f0-9]{64}$/.test(s("manifest")))return fail();
  const {data,error}=await db.rpc("book_digital_agreements",{p_item:item,p_revision:revision});
  const offer=data?.offers?.[0];
  if(error||!offer||offer.id!==agreement||offer.response!=="accepted")return fail();
  result=await db.rpc("book_review_digital_delivery",{p_item:item,p_revision:revision,p_publisher:publisher,p_manifest:s("manifest"),p_net:offer.net,p_tax:offer.tax,p_rights:s("rights"),p_terms:"digital-agreement/"+offer.id,p_editorial:s("editorial"),p_finance:s("finance"),p_publication:s("publication"),p_from:offer.sale_from,p_until:offer.sale_until});
 }else if(s("op")==="revoke"){
  result=await db.rpc("book_revoke_digital_delivery",{p_item:item,p_revision:revision});
 }else return fail();
 redirect(back+"&workflow="+(result.error?"error":"saved"));
}
