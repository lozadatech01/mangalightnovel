import Link from "next/link";
import {createClient} from "@/lib/supabase/server";
import "./customer-activity.css";
const tasks=[["digital_editions","Digital editions with access","/portal/library"],["pending_orders","Awaiting payment","/portal/orders"],["print_orders","Print orders in progress","/portal/orders"],["open_support","Open support requests","/portal/order-support"]] as const;
export default async function CustomerActivity(){
 const db=await createClient();const {data,error}=await db.rpc("manga_customer_overview");
 const raw:Record<string,unknown>=!error&&data&&typeof data==="object"&&!Array.isArray(data)?data:{};
 const n=(key:string)=>typeof raw[key]==="number"&&Number.isSafeInteger(raw[key])&&(raw[key] as number)>=0?raw[key] as number:null;
 const fmt=(key:string)=>{const v=n(key);return v===null?"—":v.toLocaleString("en-PH");};
 return <section className="customer-activity manga" aria-label="My reading & orders">
 <header><h2>My reading & orders</h2><Link href="/portal/orders">Order history →</Link></header>
 {error&&<p role="status">Activity is temporarily unavailable.</p>}
 <div className="customer-activity-items">{tasks.map(([key,label,href])=><Link key={key} href={href}><strong>{fmt(key)}</strong><span>{label}</span></Link>)}</div>
 
 </section>;
}
