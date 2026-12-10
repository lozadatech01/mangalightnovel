import {displayRecordTitle} from "@/lib/books/bookstore";
import Link from "next/link";
import {randomUUID} from "node:crypto";
import {requireAdmin} from "@/lib/auth/authorization";
import {createAdminClient} from "@/lib/supabase/admin";
import {pageNumber} from "@/lib/books/model";
import SubmitButton from "@/app/components/feedback/submit-button";
import {record} from "./actions";
type Item={order_id:string;title:string;volume_number:number;qty:number;status:string;destination:Record<string,string>;lots:{lot:string;location:string;available:number}[]|null;shipments:{shipment:string;ref:string;remaining:number}[]|null};
function Form({order,target,action,max,label}:{order:string;target:string;action:"ship"|"deliver";max:number;label:string}){
 return <details><summary>{action==="ship"?"Record dispatch":"Confirm delivery"} · {label}</summary><form className="sp-form" action={record}>
 <input type="hidden" name="order" value={order}/><input type="hidden" name="target" value={target}/><input type="hidden" name="event" value={randomUUID()}/><input type="hidden" name="action" value={action}/>
 <label>Units<input type="number" name="qty" min={1} max={max} defaultValue={max} required/></label>
 <label>{action==="ship"?"Dispatch time":"Delivery time"} (Philippines)<input type="datetime-local" name="at" required/></label>
 <label>{action==="ship"?"Carrier tracking reference":"Delivery proof reference"}<input type="text" name="evidence" minLength={3} maxLength={160} required/></label>
 <SubmitButton pendingLabel="Saving…">{action==="ship"?"Save dispatch":"Save delivery"}</SubmitButton></form></details>;
}
export default async function Orders({searchParams}:{searchParams:Promise<{page?:string;result?:string}>}){
 const staff=await requireAdmin();const params=await searchParams;const page=pageNumber(params.page);
 const result=await createAdminClient()?.rpc("book_fulfillment",{p_staff:staff.id,p_page:page});const items=result?.data as Item[]|null;
 return <main className="sr-shell"><h1>Print orders</h1>{params.result&&<p role="status">{params.result==="saved"?"Order updated.":"The change could not be recorded. Check quantities and evidence."}</p>}
 {!items?<p role="alert">Orders could not be loaded.</p>:!items.length?<p>No printed books are awaiting fulfillment on this page.</p>:items.slice(0,24).map(i=><article className="sr-card" key={i.order_id}><h2>{displayRecordTitle(i.title)} · Volume {i.volume_number}</h2>
 <p>{i.qty} ordered · {i.status==="paid"?"Awaiting dispatch":i.status==="refunded"?"Refunded · shipment outstanding":"Dispatched"}</p>
 <details><summary>Shipping details</summary><p>{i.destination.first} {i.destination.last}</p><p>{[i.destination.line,i.destination.city,i.destination.province,i.destination.postal].join(", ")}</p><p>{i.destination.phone}</p></details>
 {i.status!=="refunded"&&i.lots?.filter(l=>l.available>0).map(l=><Form key={l.lot} order={i.order_id} target={l.lot} action="ship" max={l.available} label={l.location}/>)}
 {i.shipments?.filter(s=>s.remaining>0).map(s=><Form key={s.shipment} order={i.order_id} target={s.shipment} action="deliver" max={s.remaining} label={s.ref}/>)}</article>)}
 <nav className="sr-pages">{page>1&&<Link href={'?page='+(page-1)}>Previous</Link>}{items&&items.length>24&&<Link href={'?page='+(page+1)}>Next</Link>}</nav></main>;
}
