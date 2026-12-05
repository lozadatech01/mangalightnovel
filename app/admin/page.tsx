import Link from "next/link";
import {requireAdmin} from "@/lib/auth/authorization";
import {createClient} from "@/lib/supabase/server";
import "./workdesk.css";
import {ArrowUpRight,BookOpen,Mail,PackageCheck,ScrollText} from "lucide-react";
export default async function Page(){
 await requireAdmin();const db=await createClient();const {data,error}=await db.rpc("manga_admin_overview");
 const counts:Record<string,unknown>=!error&&data&&typeof data==="object"&&!Array.isArray(data)?data:{};
 const n=(k:string)=>typeof counts[k]==="number"&&Number.isSafeInteger(counts[k])&&(counts[k] as number)>=0?counts[k] as number:null;
 const fmt=(k:string)=>n(k)?.toLocaleString("en-PH")??"—";
 const stamp=typeof counts.observed_at==="string"&&Number.isFinite(Date.parse(counts.observed_at))?new Intl.DateTimeFormat("en-PH",{dateStyle:"medium",timeStyle:"short",timeZone:"Asia/Manila"}).format(new Date(counts.observed_at)):null;

 const desk=[
 {title:"Editorial submissions",desc:"Review title proposals and publication readiness.",href:"/admin/supply-work",count:"submitted_items",unit:"submitted titles",icon:BookOpen},
 {title:"Reader assistance",desc:"Respond to purchase and reading access concerns.",href:"/admin/order-support",count:"open_support",unit:"open requests",icon:Mail},
 {title:"Unavailable digital editions",desc:"Review affected purchases and access remedies.",href:"/admin/access-remedies",count:"access_remedies",unit:"open cases",icon:ScrollText},
 {title:"Printed orders",desc:"Prepare paid orders and track dispatch.",href:"/admin/orders",count:"print_to_dispatch",unit:"awaiting dispatch",icon:PackageCheck},
 ];
 return <main className="editor-desk"><header className="ed-heading"><div><p>EDITORIAL DESK</p><h1>Publishing overview</h1><span>{stamp?"Updated "+stamp+" PHT":"Live counts unavailable"}</span></div><Link className="ed-primary" href="/admin/supply-work">Open submissions <ArrowUpRight size={16}/></Link></header>
 {error&&<p role="alert" className="ed-warning">Work counts could not be loaded. You can still open each workspace.</p>}
 <div className="ed-columns"><section className="ed-work" aria-labelledby="ed-work-heading"><h2 id="ed-work-heading">Publishing & reader care</h2>{desk.map(({title,desc,href,count,unit,icon:Icon})=><Link className="ed-task" href={href} key={href}><Icon size={20} aria-hidden/><div><h3>{title}</h3><p>{desc}</p></div><div className="ed-count"><strong>{fmt(count)}</strong><small>{unit}</small></div><ArrowUpRight className="ed-arrow" size={16} aria-hidden/></Link>)}</section>
 <aside className="ed-side"><section><h2>Supplier desk</h2><Link href="/admin/relations"><span>Unread conversations</span><b>{fmt("unread_conversations")}</b></Link><Link href="/admin/onboarding"><span>Applications awaiting review</span><b>{fmt("pending_applications")}</b></Link><Link href="/admin/relations"><span>Accepted invitations</span><b>{fmt("accepted_invitations")}</b></Link><Link href="/admin/onboarding/invite">Invite publisher <ArrowUpRight size={15}/></Link></section>
 <section><h2>Print procurement</h2><Link href="/admin/contracts"><span>Deliveries to review</span><b>{fmt("deliveries_to_review")}</b></Link><Link href="/admin/settlements"><span>Awaiting transfer</span><b>{fmt("settlements_to_transfer")}</b></Link><Link href="/admin/settlements"><span>Awaiting reconciliation</span><b>{fmt("settlements_to_reconcile")}</b></Link><Link href="/admin/settlements"><span>Settlement mismatches</span><b>{fmt("settlement_mismatches")}</b></Link><Link href="/admin/orders"><span>Dispatched print orders</span><b>{fmt("print_in_transit")}</b></Link></section></aside></div>
 <section className="ed-library"><h2>Workspaces</h2><div><Link href="/admin/catalog">Published books</Link><Link href="/admin/supply-work?view=release">Digital releases</Link><Link href="/admin/print-release">Print releases</Link><Link href="/admin/reporting/statements">Digital statements</Link><Link href="/admin/reporting/payouts">Payouts</Link><Link href="/admin/intelligence">Business intelligence</Link><Link href="/admin/finance-cube">Edition sales OLAP</Link><Link href="/admin/accounts">Account directory</Link></div></section>
 </main>;
}
