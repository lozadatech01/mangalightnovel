"use server";
import {redirect} from "next/navigation";
import {requireAdmin,requireSupplierPortal} from "@/lib/auth/authorization";
import {createClient} from "@/lib/supabase/server";
import {optionalId,integer} from "@/lib/portal/supply-model";
import {phpCentavos,manilaDateTime} from "@/lib/portal/digital-workflow";
export async function proposeAgreement(f:FormData){
 await requireAdmin();
 const item=optionalId(f.get("item")),revision=integer(f.get("revision"),2147483647);
 if(!item||!revision)redirect("/admin/supply-work");
 const back="/admin/supply-work?"+new URLSearchParams({item,version:String(revision)});
 const net=phpCentavos(String(f.get("net")??"")),tax=phpCentavos(String(f.get("tax")??""),true),from=manilaDateTime(String(f.get("from")??"")),until=manilaDateTime(String(f.get("until")??""));
 const expected=optionalId(f.get("expected"));
 if(net===null||tax===null||!from||!until||f.get("confirmed")!=="yes")redirect(back+"&workflow=error#publishing-agreement");
 const db=await createClient();
 const {error}=await db.rpc("book_propose_digital_agreement",{p_item:item,p_revision:revision,p_expected:expected,p_net:net,p_tax:tax,p_from:from,p_until:until});
 redirect(back+"&workflow="+(error?"error":"saved")+"#publishing-agreement");
}
export async function respondAgreement(f:FormData){
 await requireSupplierPortal(true);
 const item=optionalId(f.get("item")),revision=integer(f.get("revision"),2147483647),offer=optionalId(f.get("offer"));
 if(!item||!revision||!offer)redirect("/portal/supply");
 const back="/portal/supply?"+new URLSearchParams({item,version:String(revision),section:"delivery"});
 const response=String(f.get("response")??""),note=String(f.get("note")??"").trim();
 if(f.get("confirmed")!=="yes"||!["accepted","changes_requested"].includes(response)||note.length>1500||(response==="changes_requested"&&note.length<5))redirect(back+"&agreement=error#publishing-agreement");
 const db=await createClient();
 const {error}=await db.rpc("book_respond_digital_agreement",{p_item:item,p_revision:revision,p_offer:offer,p_response:response,p_note:note});
 redirect(back+"&agreement="+(error?"error":"saved")+"#publishing-agreement");
}
