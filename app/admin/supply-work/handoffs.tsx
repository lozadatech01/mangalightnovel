import Link from "next/link";
import {createAdminClient} from "@/lib/supabase/admin";
import SubmitButton from "@/app/components/feedback/submit-button";
import {price} from "@/lib/books/model";
import {applyHandoff} from "./handoff-action";
type Package={id:string;item_id:string;revision:number;work_title:string;kind:"print"|"digital";unit_number:number;pages:number;volume_number:number;accepted_units:number;location:string;item_net:number;unit_tax:number;delivery_fee:number;state:"ready"|"completed"|"changed"|"expired"};
const status={ready:"Ready",completed:"Completed",changed:"Submission changed",expired:"Expired or withdrawn"};
export default async function Handoffs({actor,item,revision,notice}:{actor:string;item?:string;revision?:number;notice?:string}){
 const r=await createAdminClient()?.rpc("book_handoff_list",{p_actor:actor,p_item:item??null,p_revision:revision??null});
 const entries=r?.data as Package[]|null;
 return <details className="sr-card" open={!item||!!notice}><summary>Chapter delivery and print stock</summary>
 {notice && <p role="status">{notice==="saved"?"Handoff recorded.":"Could not complete the handoff. Check the submission and approval."}</p>}
 {!entries ? <p role="alert">Assigned handoffs could not be loaded.</p>:!entries.length?<p>No approved chapter deliveries or print receipts are assigned to you for this selection.</p>:entries.map(e=><article key={e.id} className="sr-card"><h3>{e.work_title} · {e.kind==="print"?"Volume "+e.volume_number:"Chapter "+e.unit_number}</h3>
 <p>{e.kind==="print"?e.accepted_units+" inspected copies · "+e.location+" · "+price(e.item_net+e.unit_tax)+" per copy · "+price(e.delivery_fee)+" delivery":e.pages+" approved pages for supplier submission"} · {status[e.state]}</p>
 {!item?<Link className="sr-link" href={"/admin/supply-work?"+new URLSearchParams({item:e.item_id,version:String(e.revision)})}>Open submission</Link>:e.state==="ready"&&<form action={applyHandoff}><input type="hidden" name="item" value={e.item_id}/><input type="hidden" name="revision" value={e.revision}/><input type="hidden" name="id" value={e.id}/>
 <SubmitButton pendingLabel="Recording…">{e.kind==="print"?"Release accepted print stock":"Open chapter delivery"}</SubmitButton></form>}</article>)}</details>;
}
