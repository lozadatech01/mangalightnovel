"use server";
import {redirect} from "next/navigation";
import type {BookOffer} from "@/lib/books/model";
import {revalidatePath} from "next/cache";
import {headers} from "next/headers";
import {requirePortal} from "@/lib/auth/authorization";
import {createAdminClient} from "@/lib/supabase/admin";
import {checkoutReady,startCheckout} from "@/lib/payments/checkout";
type Checkout={order_id:string;amount_centavos:number;edition_title:string;status?:string};
async function pay(order:Checkout):Promise<never>{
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
export type CheckoutState={message?:string;offer?:BookOffer;unavailable?:boolean};
export async function checkout(_previous:CheckoutState,form:FormData):Promise<CheckoutState>{
 const {user,account,db:sessionDb}=await requirePortal();
 if(account.account_type!=="reader") redirect("/portal");
 const edition=String(form.get("edition")??"");
 const order=String(form.get("order")??"");
 const recovery=async(message:string):Promise<CheckoutState>=>{const latest=await createAdminClient()?.rpc("book_offer",{p_edition:edition});return latest?.data?{message,offer:latest.data as BookOffer}:{message:latest?.error?"Could not refresh this offer. Retry or return to Browse.":"This edition is no longer available. Return to Browse.",unavailable:!latest?.error};};
 const offer=await createAdminClient()?.rpc("book_offer",{p_edition:edition});
 if(offer?.error||!offer?.data) return recovery("This edition is unavailable. Review the current offer and retry.");
 // The authoritative offer determines the settlement path. Never trust a client flag.
 if(offer.data.school_demo===true){
  if(String(user.app_metadata?.loxada_demo)!=="true")return {message:"Purchasing this edition is currently unavailable for your account.",unavailable:true};
  const r=await sessionDb.rpc("book_school_checkout",{p_order:order,p_edition:edition,p_qty:Number(form.get("qty")),p_quote:Number(form.get("revision"))});
  if(r.error||!r.data){console.warn("internal checkout failed",{code:r.error?.code});return recovery(r.error?.code==="42501"?"Purchasing this edition is currently unavailable for your account.":"Purchase could not be completed. Current price and availability are shown below. Review and retry; your quantity is preserved.");}
  revalidatePath("/portal/library");revalidatePath("/portal/orders");redirect("/portal/orders?notice=purchased");
 }
 if(!await canPay()) return {message:"Online payment is currently unavailable. Please retry later."};
 const format=offer.data.format;
 const ship=format==="print"?Object.fromEntries(["first","last","line","city","province","postal","phone"].map(k=>[k,String(form.get(k)??"").trim()])):null;
 const db=createAdminClient();
 const result=await db?.rpc("book_begin_checkout",{p_actor:user.id,p_order:order,p_edition:edition,p_qty:Number(form.get("qty")),p_quote:Number(form.get("revision")),p_ship:ship?{...ship,country:"PH"}:null});
 if(result?.error || !result?.data || result.data.status!=="pending") return recovery("Price, availability or reservation may have changed. Review the current offer and retry.");
 return pay(result.data);
}
export async function resume(form:FormData){
 const {user,account}=await requirePortal();
 if(account.account_type!=="reader") redirect("/portal");
 if(!await canPay()) redirect("/portal/orders?notice=unavailable");
 const result=await createAdminClient()?.rpc("book_resume_order",{p_actor:user.id,p_order:form.get("order")});
 if(result?.error || !result?.data) redirect("/portal/orders?notice=changed");
 await pay(result.data);
}
