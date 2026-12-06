import Link from "next/link";
import Form from "next/form";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {requireAdmin} from "@/lib/auth/authorization";
import {createClient} from "@/lib/supabase/server";
import {closedMonths} from "@/lib/insights";
import "./cases.css";
type Subject={subject:string;revision:number};
type Outgoing={id:string;subject:string;period:string;submitted_at:string;evidence_revision:number;approved:boolean;hq_received_at:string|null;hq_outcome:string|null;hq_decided_at:string|null};
const home="/admin/opportunities";
async function submit(f:FormData){"use server";await requireAdmin();const db=await createClient();const pick=String(f.get("subject")??"");let subject="",rev=0;try{[subject,rev]=JSON.parse(pick);}catch{redirect(home+"?result=error");}
 const month=String(f.get("month")??"");const {error}=await db.rpc("department_submit_case",{p_id:String(f.get("id")??""),p_month:month,p_subject:subject,p_revision:rev,p_rationale:String(f.get("rationale")??""),p_rights:String(f.get("rights")??""),p_category:null});redirect(home+"?month="+encodeURIComponent(month)+"&result="+(error?"error":"saved"));}
export default async function Page({searchParams}:{searchParams:Promise<{month?:string;result?:string}>}){
 await requireAdmin();const q=await searchParams;const months=closedMonths();const month=months.includes(q.month??"")?q.month!:months.at(-1)!;const db=await createClient();
 const [s,o]=await Promise.all([db.rpc("department_case_subjects",{p_month:month}),db.rpc("department_outgoing_cases")]);
 const subjects=!s.error&&Array.isArray(s.data)?s.data as Subject[]:null;const cases=!o.error&&Array.isArray(o.data)?o.data as Outgoing[]:null;
 return <main className="case-workspace"><nav><Link href="/admin/intelligence">Intelligence</Link> / Opportunities</nav><h1>Opportunities</h1><Link href="/admin/disclosure-review">Disclosure review</Link>{q.result==="saved"&&<p role="status">Submitted for local review.</p>}{q.result==="error"&&<p role="alert">Could not submit. Check the current evidence and fields.</p>}
 <section><h2>Adaptation proposal</h2><Form action={home} className="case-period"><label>Evidence month<select name="month" defaultValue={month}>{months.map(m=><option key={m} value={m}>{m.slice(0,7)}</option>)}</select></label><button type="submit">Select period</button></Form>
 {!subjects?<p role="alert">Evidence unavailable.</p>:!subjects.length?<p>No approved reading evidence for this period.</p>:<form action={submit} className="case-form"><input type="hidden" name="id" value={randomUUID()}/><input type="hidden" name="month" value={month}/><label>Work<select name="subject" required defaultValue=""><option value="" disabled>Select work</option>{subjects.map(x=><option key={x.subject} value={JSON.stringify([x.subject,x.revision])}>{x.subject} · r{x.revision}</option>)}</select></label><label>Rationale<textarea name="rationale" required maxLength={500} rows={3}/></label><label>Rights inquiry<textarea name="rights" required maxLength={240} rows={2}/></label><button type="submit">Submit for review</button></form>}</section>
 <section><h2>Submitted proposals</h2>{!cases?<p role="alert">Cases unavailable.</p>:!cases.length?<p>No proposals.</p>:<ul className="case-list">{cases.map(c=><li key={c.id}><strong>{c.subject}</strong><span>{c.period.slice(0,7)} · Evidence r{c.evidence_revision}</span><span>{c.approved?"Local release approved":"Awaiting verified local approval"}</span><span>{c.hq_received_at?"HQ received "+new Date(c.hq_received_at).toLocaleString("en-PH",{timeZone:"Asia/Manila"}):"HQ receipt not confirmed"}</span>{c.hq_outcome&&<span>{c.hq_outcome==="investigate"?"Investigation approved":c.hq_outcome==="return"?"Returned for information":"Declined"}</span>}<small>{c.id}</small></li>)}</ul>}</section></main>;
}
