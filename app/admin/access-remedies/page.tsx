import Link from "next/link";
import {redirect} from "next/navigation";
import {requireAdmin} from "@/lib/auth/authorization";
import {createClient} from "@/lib/supabase/server";
import SubmitButton from "@/app/components/feedback/submit-button";
import "@/app/components/settlement.css";
const route="/admin/access-remedies";
const statuses:Record<string,string>={eligible:"Eligible for review",pending:"Awaiting independent review",approved:"Approved · refund pending",confirmed:"Refund and sale adjustment confirmed",declined:"Routine review declined",changed:"Source evidence changed",not_eligible:"Requires exception review"};
type Row={order_id:string;title:string;volume_number:number;edition_id:string;offer_revision:number;current_rights:string;original_rights:string;terms_ref:string;amount:string;net:string;created_at:string;status:string;proposal_id:string|null;proposal_evidence:string|null;rights_evidence:string|null;finance_evidence:string|null;reviewed_at:string|null;refund_id:string|null;credit_id:string|null;remedy_status:string;can_propose:boolean;can_review:boolean;can_approve:boolean;provider:string|null;charge:string|null;open_support:number};
const money=(s:string)=>{if(!/^\d+$/.test(s))return "—";const n=BigInt(s);return "₱"+(n/BigInt(100)).toLocaleString("en-PH")+"."+String(n%BigInt(100)).padStart(2,"0");};
const date=(s:string)=>new Intl.DateTimeFormat("en-PH",{dateStyle:"medium",timeStyle:"short",timeZone:"Asia/Manila"}).format(new Date(s))+" PHT";
async function save(form:FormData){"use server";
 await requireAdmin();const get=(k:string)=>String(form.get(k)??"").trim();const id=get("id"),op=get("op"),e=get("evidence"),rights=get("rights"),finance=get("finance");
 if(!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id)||!["propose","approve","decline"].includes(op)||get("confirmed")!=="yes")redirect(route+"?result=error");
 if(op==="propose"?(!e||e.length>200):(!rights||!finance||rights.length>200||finance.length>200))redirect(route+"?result=error");
 const db=await createClient();const out=op==="propose"?await db.rpc("book_propose_digital_remedy",{p_order:id,p_evidence:e}):await db.rpc("book_review_digital_remedy",{p_proposal:id,p_approved:op==="approve",p_rights:rights,p_finance:finance});
 redirect(route+"?view="+(out.error?"open&result=error":(op==="decline"?"history":"open")+"&result=saved"));
}
export default async function Page({searchParams}:{searchParams:Promise<{view?:string;page?:string;result?:string}>}){
 await requireAdmin();const q=await searchParams;const view=q.view==="history"?"history":"open";
 const page=typeof q.page==="string"&&/^\d{1,6}$/.test(q.page)?Math.max(1,Math.min(100000,Number(q.page))):1;
 const href=(v:string,p=1)=>route+"?"+new URLSearchParams({view:v,page:String(p)});
 const db=await createClient();const {data,error}=await db.rpc("book_digital_remedy_workspace",{p_view:view,p_page:page});
 const rows:Row[]=Array.isArray(data?.rows)?data.rows:[];
 return <main className="sr-shell"><h1>Digital access remedies</h1><p><Link href="/admin/order-support">Purchase support</Link> · <Link href="/admin/orders">Orders</Link></p>
 {q.result&&<p role={q.result==="saved"?"status":"alert"}>{q.result==="saved"?"Review recorded.":"Could not save. Check the current purchase and evidence."}</p>}
 {error||!data?.summary?<p role="alert">Digital remedy records unavailable.</p>:<>
 <nav className="settlement-filters" aria-label="Digital remedy views"><Link href={href("open")} aria-current={view==="open"?"page":undefined}>Affected purchases · {data.summary.open}</Link><Link href={href("history")} aria-current={view==="history"?"page":undefined}>History · {data.summary.history}</Link></nav>
 {rows.length===0?<p role="status">No records in this view.</p>:rows.slice(0,25).map(r=><article key={r.order_id} className="sr-card"><h2>{r.title} · Volume {r.volume_number}</h2><p>{statuses[r.remedy_status]??r.remedy_status} · Purchase {date(r.created_at)}</p><p>Full purchase {money(r.amount)} · Net sale adjustment {money(r.net)}{r.open_support>0?" · "+r.open_support+" open access request(s)":""}</p>
 <details><summary>Purchase and rights evidence</summary><dl className="settlement-details"><dt>Order</dt><dd>{r.order_id}</dd><dt>Edition revision</dt><dd>{r.edition_id} · {r.offer_revision}</dd><dt>Original rights</dt><dd>{r.original_rights}</dd><dt>Current rights</dt><dd>{r.current_rights}</dd><dt>Original terms</dt><dd>{r.terms_ref}</dd>{r.charge&&<><dt>Original charge</dt><dd>{r.provider} · {r.charge}</dd></>}{r.proposal_evidence&&<><dt>Proposal</dt><dd>{r.proposal_evidence}</dd></>}{r.rights_evidence&&<><dt>Rights review</dt><dd>{r.rights_evidence}</dd></>}{r.finance_evidence&&<><dt>Finance review</dt><dd>{r.finance_evidence}</dd></>}{r.reviewed_at&&<><dt>Reviewed</dt><dd>{date(r.reviewed_at)}</dd></>}{r.refund_id&&<><dt>Refund receipt</dt><dd>{r.refund_id}</dd><dt>Sale credit</dt><dd>{r.credit_id}</dd></>}</dl></details>
 {r.can_propose&&<details><summary>Propose full unavailable-access refund</summary><form action={save} className="sp-form"><input type="hidden" name="id" value={r.order_id}/><input type="hidden" name="op" value="propose"/><label>Evidence of unavailable purchased access<input name="evidence" maxLength={200} required/></label><label><input type="checkbox" name="confirmed" value="yes" required/>I checked the exact purchase and its unavailable continued access.</label><SubmitButton pendingLabel="Submitting…">Submit for review</SubmitButton></form></details>}
 {r.can_review&&r.proposal_id&&<details><summary>Independent rights and finance review</summary><form action={save} className="sp-form"><input type="hidden" name="id" value={r.proposal_id}/><label>Decision<select name="op">{r.can_approve&&<option value="approve">Approve exact full refund</option>}<option value="decline">Decline routine remedy</option></select></label><label>Rights evidence<input name="rights" required maxLength={200}/></label><label>Finance evidence<input name="finance" required maxLength={200}/></label><p>Confirm that purchased access cannot be restored and the original charge and net sale match. Approval does not send a refund.</p><label><input type="checkbox" name="confirmed" value="yes" required/>I independently verified this decision.</label><SubmitButton pendingLabel="Saving…">Record decision</SubmitButton></form></details>}
 </article>)}
 {(page>1||rows.length>25)&&<nav className="sr-pages" aria-label="Remedy pages">{page>1&&<Link href={href(view,page-1)}>Previous</Link>}<span>Page {page}</span>{rows.length>25&&page<100000&&<Link href={href(view,page+1)}>Next</Link>}</nav>}
 </>}
 </main>;
}
