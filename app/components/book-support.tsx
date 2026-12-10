import {displayRecordTitle} from "@/lib/books/bookstore";
import Link from "next/link";
import {randomUUID} from "node:crypto";
import {redirect,notFound} from "next/navigation";
import {requireAdmin,requirePortal} from "@/lib/auth/authorization";
import {createClient} from "@/lib/supabase/server";
import SubmitButton from "@/app/components/feedback/submit-button";
import BookNavigation from "@/app/components/book-navigation";
import "./settlement.css";
type View="open"|"history"|"payments";
export type Query={order?:string;view?:string;page?:string;result?:string};
type Receipt={order_id:string;title:string;volume_number:number;format:string;status:string;has_payment:boolean;can_report_access:boolean;can_report_delivery:boolean;can_cancel:boolean};
type Request={id:string;order_id:string;kind:string;detail:string;created_at:string;closed_at:string|null;closure:string|null;title:string;volume_number:number;format:string;status:string;catalog_ready:boolean|null;replies:{message:string;at:string}[];reply_count:number;print_review?:PrintReview|null};
type PrintReview={proposal_id:string|null;amount:string|null;net_credit:string|null;inspection_ref:string|null;refund_id:string|null;credit_id:string|null;proposal_evidence:string|null;review_evidence:string|null;status:string;can_propose:boolean;can_review:boolean;can_approve:boolean;inspection_options:{id:string;reference:string;remaining:number}[]};
type Payment={order_id:string;provider:string;charge:string;outcome:string;amount:string;currency:string;confirmed_at:string;evidence:string;title:string;volume_number:number;format:string;status:string;refunded:string;proposal_id:string|null;proposal_evidence:string|null;review_evidence:string|null;reviewed_at:string|null;refund_id:string|null;routine_status:string;can_propose:boolean;can_review:boolean;can_approve:boolean};
const views:Record<View,string>={open:"Open requests",history:"Closed requests",payments:"Payment cases"};
const kinds:Record<string,string>={digital_access:"Digital access",payment:"Payment",delivery:"Delivery",return:"Return",cancel:"Cancel unshipped print order"};
const states:Record<string,string>={eligible:"Eligible for routine review",pending:"Awaiting independent review",approved:"Approved · refund pending",confirmed:"Refund confirmed",declined:"Routine review declined",changed:"Evidence changed",not_eligible:"Requires other evidence or authority"};
const idOk=(v:string)=>/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const time=(s:string)=>new Intl.DateTimeFormat("en-PH",{dateStyle:"medium",timeStyle:"short",timeZone:"Asia/Manila"}).format(new Date(s))+" PHT";
const money=(s:string,c:string)=>{if(!/^\d+$/.test(s))return "—";if(c!=="PHP")return c+" "+s+" minor units";const n=BigInt(s);return "₱"+(n/BigInt(100)).toLocaleString("en-PH")+"."+String(n%BigInt(100)).padStart(2,"0");};
const readerPath="/portal/order-support",staffPath="/admin/order-support";
async function readerAction(form:FormData){"use server";
 const {account}=await requirePortal();if(account.account_type!=="reader")redirect("/portal");
 const get=(k:string)=>String(form.get(k)??"").trim();const order=get("order"),op=get("op"),id=get("id");
 const path=readerPath+"?"+new URLSearchParams(idOk(order)?{order}:{});
 const db=await createClient();let error=true;
 if(op==="request"&&idOk(order)&&Object.hasOwn(kinds,get("kind"))&&get("detail").length>=1&&get("detail").length<=500){
 const r=await db.rpc("book_request_support",{p_order:order,p_kind:get("kind"),p_detail:get("detail")});error=!!r.error;
 }else if((op==="reader_confirmed"||op==="withdrawn")&&idOk(id)&&get("confirmed")==="yes"){
 const r=await db.rpc("book_close_support",{p_request:id,p_closure:op});error=!!r.error;
 }
 redirect(path+"&result="+(error?"error":"saved"));
}
async function staffAction(form:FormData){"use server";
 await requireAdmin();const get=(k:string)=>String(form.get(k)??"").trim();const id=get("id"),op=get("op"),evidence=get("evidence"),view=op==="reply"?"open":"payments";
 if(!idOk(id)||!evidence||evidence.length>(op==="reply"?500:200)||!["reply","propose","approve","decline"].includes(op))redirect(staffPath+"?view="+view+"&result=error");
 const db=await createClient();let error=true;
 if(op==="reply"){const r=await db.rpc("book_reply_support",{p_request:id,p_message:evidence});error=!!r.error;}
 else if(get("confirmed")==="yes"){
 if(op==="propose"&&idOk(get("order"))&&get("provider")&&get("charge")){const r=await db.rpc("book_propose_duplicate_refund",{p_id:id,p_order:get("order"),p_provider:get("provider"),p_charge:get("charge"),p_evidence:evidence});error=!!r.error;}
 else if(op==="approve"||op==="decline"){const r=await db.rpc("book_review_duplicate_refund",{p_id:id,p_approved:op==="approve",p_evidence:evidence});error=!!r.error;}
 }
 redirect(staffPath+"?view="+view+"&result="+(error?"error":"saved"));
}
async function printAction(form:FormData){"use server";
 await requireAdmin();
 const get=(k:string)=>String(form.get(k)??"").trim(),id=get("id"),op=get("op"),evidence=get("evidence"),path=staffPath+"?view=open&result=";
 if(!idOk(id)||!evidence||evidence.length>200||get("confirmed")!=="yes")redirect(path+"error");
 const db=await createClient();let ok=false;
 if(op==="inspect"){
 const at=get("at"),units=Number(get("units")),sellable=Number(get("sellable")),delivery=get("delivery"),event=get("event");
 if(idOk(delivery)&&idOk(event)&&/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(at)&&Number.isSafeInteger(units)&&units>=1&&Number.isSafeInteger(sellable)&&sellable>=0&&sellable<=units){
 const r=await db.rpc("book_inspect_print_return",{p_request:id,p_id:event,p_delivery:delivery,p_at:at+":00+08:00",p_units:units,p_sellable:sellable,p_evidence:evidence});ok=!r.error&&r.data===true;}
 }else if(op==="propose"){const r=await db.rpc("book_propose_print_remedy",{p_request:id,p_evidence:evidence});ok=!r.error;}
 else if(op==="approve"||op==="decline"){const r=await db.rpc("book_review_print_remedy",{p_id:id,p_approved:op==="approve",p_evidence:evidence});ok=!r.error;}
 redirect(path+(ok?"saved":"error"));
}
function PrintReviewPanel({r}:{r:Request}){
 const v=r.print_review;if(!v)return null;
 return <section aria-label="Printed order remedy"><h3>Printed order remedy</h3><p><strong>{states[v.status]??"Review unavailable"}</strong>{v.amount!==null&&" · "+money(v.amount,"PHP")}</p>
 {v.net_credit!==null&&<p>Original net sales credit: {money(v.net_credit,"PHP")}. {r.kind==="cancel"?"No delivered sale to reverse.":"Posted only on confirmed refund."}</p>}
 {r.kind==="cancel"&&v.proposal_id&&["pending","approved","changed"].includes(v.status)&&<p>Dispatch on hold pending resolution.</p>}
 {v.inspection_options?.filter(d=>d.remaining>0).map(d=><details key={d.id}><summary>Record inspection · {d.reference}</summary><form className="sp-form" action={printAction}><input type="hidden" name="op" value="inspect"/><input type="hidden" name="id" value={r.id}/><input type="hidden" name="event" value={randomUUID()}/><input type="hidden" name="delivery" value={d.id}/><label>Received units<input type="number" name="units" min={1} max={d.remaining} defaultValue={d.remaining} required/></label><label>Inspected sellable units<input type="number" name="sellable" min={0} max={d.remaining} defaultValue={0} required/></label><label>Inspection time (Philippines)<input type="datetime-local" name="at" required/></label><label>Verified inspection reference<input name="evidence" minLength={3} maxLength={160} required/></label><label><input type="checkbox" name="confirmed" value="yes" required/>I checked the actual returned units and stock condition. Only sellable units return to available stock.</label><SubmitButton pendingLabel="Recording…">Record inspection</SubmitButton></form></details>)}
 {(v.proposal_evidence||v.inspection_ref||v.refund_id)&&<details><summary>Linked evidence</summary>{v.inspection_ref&&<p>Inspection: {v.inspection_ref}</p>}{v.proposal_evidence&&<p>Proposal: {v.proposal_evidence}</p>}{v.review_evidence&&<p>Independent review: {v.review_evidence}</p>}{v.refund_id&&<p>Confirmed refund: {v.refund_id}</p>}{v.credit_id&&<p>Posted credit: {v.credit_id}</p>}</details>}
 {v.can_propose&&<details><summary>Propose exact refund</summary><form className="sp-form" action={printAction}><input type="hidden" name="id" value={r.id}/><input type="hidden" name="op" value="propose"/><p>{r.kind==="cancel"?"Full paid amount, including shipping. Dispatch will be held until review and refund confirmation.":"Original item price and tax, excluding shipping. Routine scope: full eligible unused return."}</p><label>Verified payment and eligibility evidence<input name="evidence" maxLength={200} required/></label><label><input type="checkbox" name="confirmed" value="yes" required/>I verified the original payment and {r.kind==="cancel"?"unshipped status":"eligible unused returned goods"}.</label><SubmitButton pendingLabel="Submitting…">Submit for finance review</SubmitButton></form></details>}
 {v.can_review&&v.proposal_id&&<details><summary>Independent finance review</summary><form action={printAction} className="sp-form"><input type="hidden" name="id" value={v.proposal_id}/><label>Decision<select name="op">{v.can_approve&&<option value="approve">Approve exact refund</option>}<option value="decline">Decline routine review</option></select></label><label>Independent verification evidence<input name="evidence" maxLength={200} required/></label><label><input type="checkbox" name="confirmed" value="yes" required/>I independently checked the purchase and remedy evidence.</label><SubmitButton pendingLabel="Saving…">Record decision</SubmitButton></form></details>}
 </section>;
}
function RequestCard({r,staff,order}:{r:Request;staff:boolean;order:string}){
 return <article className="sr-card"><h2>{displayRecordTitle(r.title)} · Volume {r.volume_number}</h2><p>{kinds[r.kind]} · {r.closed_at?(r.closure==="withdrawn"?"Withdrawn":r.closure==="refund_confirmed"?"Refund confirmed":"Reader confirmed resolution"):r.reply_count?"Response received":"Open"} · {time(r.created_at)}</p><p style={{whiteSpace:"pre-wrap",overflowWrap:"anywhere"}}>{r.detail}</p>
 {staff&&<details><summary>Purchase context</summary><p>Order {r.order_id} · {r.format} · {r.status.replaceAll("_"," ")}</p>{r.catalog_ready!==null&&<p>Catalog readiness: {r.catalog_ready?"Ready":"Requires review"} (not a playback or reading test).</p>}</details>}
 {r.replies.length>0&&<section><h3>Support replies</h3>{r.reply_count>r.replies.length&&<p>Showing latest {r.replies.length} of {r.reply_count} replies.</p>}{r.replies.map((reply,i)=><div key={i}><small>{time(reply.at)}</small><p style={{whiteSpace:"pre-wrap",overflowWrap:"anywhere"}}>{reply.message}</p></div>)}</section>}
 {r.closed_at&&<p>Closed {time(r.closed_at)}</p>}
 {staff&&r.print_review&&<PrintReviewPanel r={r}/>}
 {!r.closed_at&&staff&&<form className="sp-form" action={staffAction}><input type="hidden" name="op" value="reply"/><input type="hidden" name="id" value={r.id}/><label>Reply to reader<textarea name="evidence" maxLength={500} required rows={3}/></label><SubmitButton pendingLabel="Sending…">Send reply</SubmitButton></form>}
 {!r.closed_at&&!staff&&<details><summary>Close request</summary><form className="sp-form" action={readerAction}><input type="hidden" name="id" value={r.id}/><input type="hidden" name="order" value={order}/><label>Reason<select name="op">{r.reply_count>0&&<option value="reader_confirmed">My issue is resolved</option>}<option value="withdrawn">Withdraw my request</option></select></label><label><input type="checkbox" name="confirmed" value="yes" required/>Confirm closing this request.</label><SubmitButton pendingLabel="Closing…">Close request</SubmitButton></form></details>}
 </article>;
}
function PaymentCard({r}:{r:Payment}){
 return <article className="sr-card"><h2>{displayRecordTitle(r.title)} · Volume {r.volume_number}</h2><p>{r.outcome==="mismatch"?"Payment mismatch":"Refund required"} · {money(r.amount,r.currency)} · {time(r.confirmed_at)}</p><p>Confirmed refunds: {money(r.refunded,r.currency)} · {states[r.routine_status]}</p>
 <details><summary>Payment and review evidence</summary><p>Order {r.order_id}</p><p>{r.provider} · {r.charge}</p><p>{r.evidence}</p>{r.proposal_evidence&&<p>Proposal: {r.proposal_evidence}</p>}{r.review_evidence&&<p>Finance review: {r.review_evidence}</p>}{r.reviewed_at&&<p>{time(r.reviewed_at)}</p>}{r.refund_id&&<p>Confirmed refund: {r.refund_id}</p>}</details>
 {r.can_propose&&<details><summary>Propose exact duplicate refund</summary><form action={staffAction} className="sp-form"><input type="hidden" name="id" value={randomUUID()}/><input type="hidden" name="op" value="propose"/><input type="hidden" name="order" value={r.order_id}/><input type="hidden" name="provider" value={r.provider}/><input type="hidden" name="charge" value={r.charge}/><label>Verified duplicate payment evidence<input name="evidence" maxLength={200} required/></label><label><input type="checkbox" name="confirmed" value="yes" required/>I verified this exact duplicate payment.</label><SubmitButton pendingLabel="Submitting…">Submit for finance review</SubmitButton></form></details>}
 {r.can_review&&r.proposal_id&&<details><summary>Independent finance review</summary><form action={staffAction} className="sp-form"><input type="hidden" name="id" value={r.proposal_id}/><label>Decision<select name="op">{r.can_approve&&<option value="approve">Approve exact refund</option>}<option value="decline">Decline routine request</option></select></label><label>Independent evidence<input name="evidence" maxLength={200} required/></label><label><input type="checkbox" name="confirmed" value="yes" required/>I independently verified the charge and decision.</label><SubmitButton pendingLabel="Saving…">Record decision</SubmitButton></form></details>}
 </article>;
}
export default async function BookSupport({staff,query}:{staff:boolean;query:Query}){
 if(staff)await requireAdmin();else if((await requirePortal()).account.account_type!=="reader")redirect("/portal");
 const order=staff?"":query.order??"";if(order&&!idOk(order))notFound();
 const page=typeof query.page==="string"&&/^\d{1,6}$/.test(query.page)?Math.max(1,Math.min(100000,Number(query.page))):1;
 const view:View=typeof query.view==="string"&&Object.hasOwn(views,query.view)?query.view as View:"open";
 const db=await createClient();
 const response=staff?await db.rpc("book_support_workspace",{p_view:view,p_page:page}):await db.rpc("book_my_support",{p_order:order||null,p_page:page});
 const data=response.error?null:response.data,rows:(Request|Payment)[]=Array.isArray(data?.rows)?data.rows:[],receipt:Receipt|null=data?.order??null;
 const href=(p:number)=> (staff?staffPath:readerPath)+"?"+new URLSearchParams({page:String(p),...(staff?{view}:order?{order}:{})});
 return <main className={staff?"sr-shell":"sr-shell press-library"}><h1>{staff?"Purchase support":"My purchase support"}</h1>{staff?<p><Link href="/admin/orders">Print orders</Link> · <Link href="/admin/access-remedies">Digital access remedies</Link></p>:<><BookNavigation current="Orders"/><p><Link href="/portal/orders">Back to orders</Link>{order&&<> · <Link href={readerPath}>All support requests</Link></>}</p></>}
 {query.result&&<p role={query.result==="saved"?"status":"alert"}>{query.result==="saved"?"Saved.":"Unable to save. Check the current request and try again."}</p>}
 {!data?<p role="alert">Support records unavailable.</p>:<>
 {staff&&<nav className="settlement-filters" aria-label="Support views">{(Object.keys(views) as View[]).map(v=><Link key={v} href={staffPath+"?view="+v} aria-current={v===view?"page":undefined}>{views[v]} · {data.summary?.[v]??"—"}</Link>)}</nav>}
 {receipt&&<section className="sr-card"><h2>{displayRecordTitle(receipt.title)} · Volume {receipt.volume_number}</h2><p>{receipt.format==="digital"?"Digital edition":"Printed edition"}</p>{<form className="sp-form" action={readerAction}><input type="hidden" name="op" value="request"/><input type="hidden" name="order" value={receipt.order_id}/><label>Issue<select name="kind"><option value="payment">Payment</option>{receipt.can_report_access&&<option value="digital_access">Purchased reading access</option>}{receipt.can_report_delivery&&<><option value="delivery">Delivery</option><option value="return">Return</option></>}{receipt.can_cancel&&<option value="cancel">Cancel unshipped print order</option>}</select></label><label>Describe the issue<textarea name="detail" maxLength={500} required rows={4}/></label><p>Do not include passwords, card details or other sensitive information. For print cancellation, request the entire unshipped order. For returns, describe the reason and returned quantities.</p><SubmitButton pendingLabel="Sending…">Send support request</SubmitButton></form>}</section>}
 {!rows.length?<p role="status">No support records in this view.</p>:rows.slice(0,25).map(r=>"charge" in r?<PaymentCard key={r.provider+":"+r.charge} r={r}/>:<RequestCard key={r.id} r={r} staff={staff} order={order}/>)}
 {(page>1||rows.length>25)&&<nav className="sr-pages" aria-label="Support pages">{page>1&&<Link href={href(page-1)}>Previous</Link>}<span>Page {page}</span>{rows.length>25&&page<100000&&<Link href={href(page+1)}>Next</Link>}</nav>}
 </>}
 </main>;
}
