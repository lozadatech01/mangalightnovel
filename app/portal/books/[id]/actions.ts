"use server";
import {redirect} from "next/navigation";
import {headers} from "next/headers";
import {requirePortal} from "@/lib/auth/authorization";
import {createAdminClient} from "@/lib/supabase/admin";
import {checkoutReady,startCheckout} from "@/lib/payments/checkout";
type Checkout={order_id:string;amount_centavos:number;edition_title:string;status?:string};
async function pay(order:Checkout){
 let url:string;
 try {
   const session=await startCheckout({orderId:order.order_id,amountCentavos:order.amount_centavos,label:order.edition_title,returnPath:"/portal/orders"});url=session.checkoutUrl;
 } catch {redirect("/portal/orders?notice=pending");}
 redirect(url);
}
async function canPay(){
 if(!checkoutReady()) return false;
 // The V2 offer is Philippine-only. Production ingress supplies the country header.
 return process.env.VERCEL_ENV!=="production" || (await headers()).get("x-vercel-ip-country")==="PH";
}
export async function checkout(form:FormData){
 const {user,account,db:sessionDb}=await requirePortal();
 if(account.account_type!=="reader") redirect("/portal");
 const edition=String(form.get("edition")??"");
 const order=String(form.get("order")??"");
 const school=form.get("school")==="yes";
 if(school){
  const r=await sessionDb.rpc("book_school_checkout",{p_order:order,p_edition:edition,p_qty:Number(form.get("qty")),p_quote:Number(form.get("revision"))});
  redirect(r.error||!r.data?"/portal/orders?notice=changed":"/portal/orders");
 }
 if(!await canPay()) redirect("/portal/orders?notice=unavailable");
 const offer=await createAdminClient()?.rpc("book_offer",{p_edition:edition});
 if(offer?.error||!offer?.data||offer.data.school_demo) redirect("/portal/orders?notice=unavailable");
 const format=form.get("format");
 const ship=format==="print"?Object.fromEntries(["first","last","line","city","province","postal","phone"].map(k=>[k,String(form.get(k)??"").trim()])):null;
 const db=createAdminClient();
 const result=await db?.rpc("book_begin_checkout",{p_actor:user.id,p_order:order,p_edition:edition,p_qty:Number(form.get("qty")),p_quote:Number(form.get("revision")),p_ship:ship?{...ship,country:"PH"}:null});
 if(result?.error || !result?.data || result.data.status!=="pending") redirect("/portal/orders?notice=changed");
 await pay(result.data);
}
export async function resume(form:FormData){
 const {user,account}=await requirePortal();
 if(account.account_type!=="reader") redirect("/portal");
 if(!await canPay()) redirect("/portal/orders?notice=unavailable");
 const result=await createAdminClient()?.rpc("book_resume_order",{p_actor:user.id,p_order:form.get("order")});
 if(result?.error || !result?.data) redirect("/portal/orders?notice=changed");
 await pay(result.data);
}
