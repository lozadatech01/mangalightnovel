"use server";
import {revalidatePath} from "next/cache";
import {redirect} from "next/navigation";
import {requireAdmin} from "@/lib/auth/authorization";
import {optionalId,integer} from "@/lib/portal/supply-model";
import {createAdminClient} from "@/lib/supabase/admin";
export async function applyHandoff(form:FormData){
 const staff=await requireAdmin();
 const item=optionalId(form.get("item")),id=optionalId(form.get("id")),revision=integer(form.get("revision"),2147483647);
 if(!item||!id||!revision) redirect("/admin/supply-work");
 const result=await createAdminClient()?.rpc("book_apply_handoff",{p_actor:staff.id,p_id:id,p_item:item,p_revision:revision});
 if(result?.data && !result.error){
   for(const path of ["/books","/portal","/portal/supply","/admin/supply-work"]) revalidatePath(path);
 }
 redirect("/admin/supply-work?"+new URLSearchParams({item,version:String(revision),handoff:result?.data&&!result.error?"saved":"failed"}));
}
