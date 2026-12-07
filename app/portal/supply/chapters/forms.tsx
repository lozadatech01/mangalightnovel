import SubmitButton from "@/app/components/feedback/submit-button";
import { stagePage } from "./actions";
import { createAdminClient } from "@/lib/supabase/admin";
import {createClient} from "@/lib/supabase/server";
type Permit={id:string;unit_position:number;kind:string;page_count:number;received:number[]};
const states:Record<string,string>={awaiting_pages:"Awaiting chapter files",awaiting_review:"Files received — awaiting review",approved:"Approved — awaiting publication",published:"Published",scheduled:"Publication scheduled",sale_ended:"Sale period ended",sales_paused:"New sales paused",access_withdrawn:"Reading access withdrawn",revoked:"Delivery revoked",expired:"Permission or approval expired",superseded:"Replaced by a newer submission",held:"Awaiting updated review"};
type Status={state:string;volume:number;chapters:number;received_pages:number;expected_pages:number;edition_id:string|null;sale_from:string|null;sale_until:string|null};
const date=(v:string)=>new Intl.DateTimeFormat("en-PH",{dateStyle:"medium",timeStyle:"short",timeZone:"Asia/Manila"}).format(new Date(v))+" PHT";
export default async function ChapterForms({reader,item,revision,current}:{reader:string;item:string;revision:number;current:boolean}) {
 const db=createAdminClient(),owned=await createClient();
 const [status,result]=await Promise.all([owned.rpc("book_supplier_digital_status",{p_item:item,p_revision:revision}),current?db?.rpc("supplier_chapter_deliveries",{p_actor:reader,p_item:item}):undefined]);
 const w:Status|null=!status.error&&status.data&&typeof status.data.state==="string"?status.data:null;
 const rows=current&&result&&!result.error&&Array.isArray(result.data)?result.data as Permit[]:null;
 return <>{w?<section className="sr-card"><h3>Volume {w.volume} · Digital publication</h3><p role="status">{states[w.state]??"Status unavailable"}</p><p>{w.received_pages}/{w.expected_pages} pages · {w.chapters} chapters</p>{w.expected_pages>0&&<progress aria-label="Volume delivery progress" value={w.received_pages} max={w.expected_pages}/>}{w.edition_id&&w.sale_from&&w.sale_until&&<p>Sale period: {date(w.sale_from)} – {date(w.sale_until)}</p>}</section>:null}
 {current&&!rows?<p>Chapter delivery permissions are unavailable.</p>:current&&rows?.length===0&&!w?<p>There is no open chapter delivery permission for this submission.</p>:null}
 {(rows??[]).map(p=>{
   const missing=Array.from({length:p.page_count},(_,i)=>i+1).filter(n=>!p.received.includes(n));
   return <section key={p.id} className="sr-card"><h3>Chapter {p.unit_position} pages</h3>
   <p>{p.received.length} of {p.page_count} received</p><progress aria-label="Chapter delivery progress" value={p.received.length} max={p.page_count}/><details><summary>Page checklist ({missing.length} missing)</summary><p>{p.received.length?"Received: "+p.received.slice().sort((a,b)=>a-b).join(", "):"No pages received yet."}</p><p>{missing.length?"Still needed: "+missing.join(", "):"All expected pages received."}</p></details>
   {missing.length>0 && <form action={stagePage} className="sr-form">
   <input type="hidden" name="item" value={item}/><input type="hidden" name="delivery" value={p.id}/>
   <label>Page number<select name="page">{missing.map(n=><option key={n}>{n}</option>)}</select></label>
   {p.kind==="MANGA"?<label>Page image (PNG, JPEG or WebP, up to 768 KiB)<input type="file" name="image" required accept="image/png,image/jpeg,image/webp"/></label>:<label>Page text<textarea name="body" maxLength={50000} required/></label>}
   <SubmitButton pendingLabel="Uploading page…">Submit page</SubmitButton></form>}</section>;
 })}</>;
}
