"use server";
import {redirect} from "next/navigation";
import {requireAdmin} from "@/lib/auth/authorization";
import {createAdminClient} from "@/lib/supabase/admin";
export async function record(form:FormData){
 const staff=await requireAdmin();
 const at=String(form.get("at")??"");
 if(!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(at)) redirect("/admin/orders?result=invalid");
 const r=await createAdminClient()?.rpc("book_record_fulfillment",{p_staff:staff.id,p_event:form.get("event"),p_order:form.get("order"),p_target:form.get("target"),p_qty:Number(form.get("qty")),p_at:at+":00+08:00",p_evidence:form.get("evidence"),p_action:form.get("action")});
 redirect("/admin/orders?result="+(r?.data===true?"saved":"invalid"));
}
