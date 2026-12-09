import Link from "next/link";
import {createClient} from "@/lib/supabase/server";
import SubmitButton from "@/app/components/feedback/submit-button";
import {saveDigitalWorkflow} from "./workflow-action";
type Chapter={id:string;position:number;expected:number;received:number;digest:string|null;valid:boolean};
type Work={qualified:boolean;can_open:boolean;can_review:boolean;can_revoke:boolean;ready:boolean;manifest_digest:string;plan:{work:string;volume:number;expires:string;approval:string|null;permission:string;reviewed_at:string|null;revoked_at:string|null}|null;chapters:Chapter[];publishers:{id:string;label:string}[]};
const date=(v:string)=>new Intl.DateTimeFormat("en-PH",{dateStyle:"medium",timeStyle:"short",timeZone:"Asia/Manila"}).format(new Date(v))+" PHT";
export default async function DigitalWorkflow({item,revision,result}:{item:string;revision:number;result:string}){
 const db=await createClient();const [r,draft]=await Promise.all([db.rpc("book_digital_workflow",{p_item:item,p_revision:revision}),db.rpc("author_draft_delivery_outline",{p_item:item,p_revision:revision})]);
 const outline=!draft.error&&Array.isArray(draft.data)?draft.data as {volume:number;chapter:number;saved:number;last_page:number}[]:[];
 const w:Work|null=!r.error&&r.data&&Array.isArray(r.data.chapters)&&Array.isArray(r.data.publishers)?r.data:null;
 const hidden=<><input type="hidden" name="item" value={item}/><input type="hidden" name="revision" value={revision}/></>;
 const next=!w?"Unavailable":w.plan?.revoked_at?"Delivery revoked":w.plan?.approval?"Release approval recorded":w.can_review?"Review delivered files and terms":w.plan?(w.ready?"Awaiting authorized reviewer":"Waiting for supplier delivery"):w.can_open?"Authorize content delivery":w.qualified?"Awaiting authorized rights reviewer":"Supplier qualification required";
 return <section className="sr-card licensing-stage"><div className="licensing-stage-head"><div><p className="licensing-kicker">Digital publishing · Next step</p><h3>{next}</h3></div>{w?.plan&&<span className="licensing-state">Volume {w.plan.volume}</span>}</div>
 {result&&<p role={result==="saved"?"status":"alert"}>{result==="saved"?"Record saved.":"Could not save. Check the current submission, evidence and delegated authority."}</p>}
 {!w?<p role="status">Digital delivery information unavailable.</p>:<>
 {!w.qualified&&!w.plan&&<p>Verify the supplier application and, for publishers, current supply qualification first.</p>}
 {w.plan?<><p>Volume {w.plan.volume} · Work {w.plan.work}</p><p>{w.plan.revoked_at?"Delivery revoked":w.plan.approval?"Release approval recorded":w.ready?"All chapters received":"Awaiting complete delivery"} · Permission until {date(w.plan.expires)}</p>
 <details className="licensing-secondary"><summary>Delivery permission reference</summary><p className="sp-statement">{w.plan.permission}</p></details>
 <ul className="sr-list">{w.chapters.map(c=><li key={c.id}><strong>Chapter {c.position}</strong> · {c.received}/{c.expected} pages{w.ready&&c.valid&&(w.can_review||w.plan?.approval)&&<p><Link href={"/admin/supply-work/chapter-preview?"+new URLSearchParams({item,revision:String(revision),delivery:c.id,page:"1",manifest:w.manifest_digest})}>Inspect delivered pages</Link></p>}{c.digest&&<details><summary>Manifest digest</summary><code style={{overflowWrap:"anywhere"}}>{c.digest}</code></details>}</li>)}</ul>
 </>:w.can_open?<form action={saveDigitalWorkflow} className="sp-form licensing-form">{hidden}<input type="hidden" name="op" value="open"/>
 {outline.length>0&&<div className="sr-alert"><strong>Author's prepared content</strong><p>Use the matching volume and chapter counts when opening delivery. These are author-declared draft counts, not reviewed files.</p><ul>{outline.map(x=><li key={x.volume+"/"+x.chapter}>Volume {x.volume} · Chapter {x.chapter}: {x.saved} saved / {x.last_page} numbered pages{x.saved!==x.last_page?" (gaps)":""}</li>)}</ul></div>}
 <label>Volume number<input type="number" name="volume" min="1" max="10000" required/></label>
 <details className="licensing-secondary"><summary>Link an existing work (optional)</summary><label>Existing work ID<input name="work" maxLength={160}/></label></details>
 <label>Pages per chapter, in order<input name="pages" placeholder="20, 24, 18" required maxLength={500}/><small>Enter one page count for each chapter, separated by commas.</small></label>
 <label>Verified delivery permission reference<input name="permission" required maxLength={300}/></label>
 <label>Delivery permission expires (PHT)<input type="datetime-local" name="expires" required/></label>
 <label className="sp-check"><input type="checkbox" name="confirmed" value="yes" required/>Verify title, delivery format, and rights to submit these files.</label><SubmitButton className="licensing-primary" pendingLabel="Opening delivery…">Authorize chapter delivery</SubmitButton>
 </form>:w.qualified?<p>Awaiting an authorized rights reviewer or an existing delivery permission.</p>:null}
 {w.can_review&&w.publishers.length>0&&<details open className="licensing-review"><summary>Review price, rights and publication terms</summary><form action={saveDigitalWorkflow} className="sp-form licensing-form">{hidden}<input type="hidden" name="op" value="review"/><input type="hidden" name="manifest" value={w.manifest_digest}/>
 <label>Independent editorial publisher<select name="publisher" defaultValue="" required><option value="" disabled>Choose staff member</option>{w.publishers.map(p=><option key={p.id} value={p.id}>{p.label}</option>)}</select></label>
 <fieldset><legend>Commercial terms</legend><div className="licensing-grid"><label>Net volume price (PHP)<input name="net" inputMode="decimal" placeholder="100.00" required/></label><label>Tax (PHP)<input name="tax" inputMode="decimal" defaultValue="0" required/></label></div></fieldset>
 <p>Standard earnings: 80% rights holder, 20% LOXADA, after refunds and tax.</p>
 {([["rights","Worldwide web and continuing paid access rights"],["terms","Agreed pricing and supplier terms"],["editorial","Editorial review of exact delivered files"],["finance","Independent finance review"],["publication","Publication reference"]] as const).map(([name,label])=><label key={name}>{label}<input name={name} required maxLength={300}/></label>)}
 <label>Sale starts (PHT)<input name="from" type="datetime-local" required/></label><label>Sale ends (PHT)<input name="until" type="datetime-local" required/></label>
 <label className="sp-check"><input type="checkbox" name="confirmed" value="yes" required/>Inspect the delivered pages and independently verify the exact chapter manifest, price, terms and continuing access rights.</label><SubmitButton className="licensing-primary" pendingLabel="Recording approval…">Approve for editorial publication</SubmitButton>
 </form></details>}
 {w.can_review&&w.publishers.length===0&&<p>Awaiting a separate authorized editorial staff member.</p>}
 {w.can_revoke&&<details className="licensing-secondary"><summary>Revoke unpublished delivery</summary><form action={saveDigitalWorkflow} className="sp-form">{hidden}<input type="hidden" name="op" value="revoke"/><label className="sp-check"><input type="checkbox" name="confirmed" value="yes" required/>Stop this delivery and preserve its history. A new submission revision is required.</label><SubmitButton pendingLabel="Revoking…">Revoke delivery</SubmitButton></form></details>}
 </>}
 </section>;
}
