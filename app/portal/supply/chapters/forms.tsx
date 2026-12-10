import SubmitButton from "@/app/components/feedback/submit-button";
import {AgreementPanel,type AgreementRead} from "@/app/components/digital-agreement";
import { stagePage, deliverPreparedPages } from "./actions";
import { createAdminClient } from "@/lib/supabase/admin";
import {createClient} from "@/lib/supabase/server";
type Permit={id:string;unit_position:number;kind:string;page_count:number;received:number[]};
const states:Record<string,string>={awaiting_pages:"Awaiting chapter files",awaiting_review:"Files received — awaiting review",approved:"Approved — awaiting publication",published:"Published",scheduled:"Publication scheduled",sale_ended:"Sale period ended",sales_paused:"New sales paused",access_withdrawn:"Reading access withdrawn",revoked:"Delivery revoked",expired:"Permission or approval expired",superseded:"Replaced by a newer submission",held:"Awaiting updated review"};
type Status={state:string;volume:number;chapters:number;received_pages:number;expected_pages:number;edition_id:string|null;sale_from:string|null;sale_until:string|null};
const date=(v:string)=>new Intl.DateTimeFormat("en-PH",{dateStyle:"medium",timeStyle:"short",timeZone:"Asia/Manila"}).format(new Date(v))+" PHT";
export default async function ChapterForms({reader,item,revision,current,creator=false}:{reader:string;item:string;revision:number;current:boolean;creator?:boolean}) {
 const db=createAdminClient(),owned=await createClient();
 const [status,result,prepared,terms]=await Promise.all([owned.rpc("book_supplier_digital_status",{p_item:item,p_revision:revision}),current?db?.rpc("supplier_chapter_deliveries",{p_actor:reader,p_item:item}):undefined,creator&&current?db?.rpc("author_prepared_delivery_counts",{p_actor:reader,p_item:item,p_revision:revision}):undefined,owned.rpc("book_digital_agreements",{p_item:item,p_revision:revision})]);
 const ready=new Map<string,number>(prepared&&!prepared.error&&Array.isArray(prepared.data)?prepared.data.map((x:{delivery:string;ready:number})=>[x.delivery,x.ready]):[]);
 const w:Status|null=!status.error&&status.data&&typeof status.data.state==="string"?status.data:null;
 const rows=current&&result&&!result.error&&Array.isArray(result.data)?result.data as Permit[]:null;
 const agreement:AgreementRead|null=!terms.error&&terms.data&&Array.isArray(terms.data.offers)?terms.data:null;
 return <>{(w||terms.error)&&<AgreementPanel data={agreement} unavailable={!!terms.error} item={item} revision={revision} staff={false} current={current}/>}{w?<section className="sr-card"><h3>Volume {w.volume} · Digital publication</h3><p role="status">{states[w.state]??"Status unavailable"}</p><p>{w.received_pages}/{w.expected_pages} pages · {w.chapters} chapters</p>{w.expected_pages>0&&<progress aria-label="Volume delivery progress" value={w.received_pages} max={w.expected_pages}/>}{w.edition_id&&w.sale_from&&w.sale_until&&<p>Sale period: {date(w.sale_from)} – {date(w.sale_until)}</p>}</section>:null}
 {current&&!rows?<p role="alert">Could not check delivery permission. Reload before sending files.</p>:current&&rows?.length===0&&!w?<section className="sr-card"><h3>Waiting for editorial review</h3><p>No action required until the editorial team authorizes delivery. {creator?"Your prepared pages remain private under Content.":""}</p></section>:null}
 {creator&&w?.state==="awaiting_pages"&&rows&&rows.some(p=>(ready.get(p.id)??0)>0)&&<section className="sr-card"><h3>Send prepared content</h3><p>Deliver your saved pages to the authorized Volume {w.volume} without uploading them again. Missing pages can still be supplied below.</p>{rows.filter(p=>(ready.get(p.id)??0)>0).map(p=><form key={p.id} action={deliverPreparedPages} className="sr-actions"><input type="hidden" name="item" value={item}/><input type="hidden" name="revision" value={revision}/><input type="hidden" name="delivery" value={p.id}/><SubmitButton pendingLabel="Delivering…">Send {Math.min(10,ready.get(p.id)??0)} prepared Chapter {p.unit_position} page(s)</SubmitButton></form>)}</section>}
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
