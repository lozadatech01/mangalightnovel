import Link from "@/app/components/workspace-link";
import {redirect} from "next/navigation";
import SupplierPanelHeader from "@/app/components/supplier-panel-header";
import type {requirePortal} from "@/lib/auth/authorization";
import {departmentId,supplierWorkPanelName} from "@/lib/portal/config";
import {readSupplierConversation} from "@/lib/portal/supplier-panel";
import {applicationStep,hasUnreadSupplierActivity} from "@/lib/portal/supplier-panel-state";
import "./supplier-workdesk.css";
type Identity=Awaited<ReturnType<typeof requirePortal>>;
const timeFormat=new Intl.DateTimeFormat("en-PH",{dateStyle:"medium",timeStyle:"short",timeZone:"Asia/Manila"});
export default async function SupplierPanel({identity,description,submitted,failed}:{identity:Identity;description:string;submitted:boolean;failed:boolean}){
 const {account,user,db}=identity;
 const [application,conversation,summary]=await Promise.all([db.from("supplier_applications").select("status").eq("user_id",user.id).maybeSingle(),readSupplierConversation(identity),db.rpc("manga_supplier_overview")]);
 const step=applicationStep(application.data?.status??null,!!application.error),relation=conversation.data,unread=hasUnreadSupplierActivity(relation);
 const verified=!application.error&&application.data?.status==="verified";
 if(account.account_type==="creator"&&!verified)redirect("/portal/application");
 const raw:Record<string,unknown>=!summary.error&&summary.data&&typeof summary.data==="object"&&!Array.isArray(summary.data)?summary.data:{};
 const fmt=(key:string)=>typeof raw[key]==="number"&&Number.isSafeInteger(raw[key])&&(raw[key] as number)>=0?(raw[key] as number).toLocaleString("en-PH"):"—";
 const workTitle=supplierWorkPanelName(account.account_type)??"Titles & manuscripts";
 const statusTime=typeof relation?.last_message_at==="string"&&Number.isFinite(Date.parse(relation.last_message_at))?timeFormat.format(new Date(relation.last_message_at)):null;
 return <main className="sr-shell sp-panel supplier-desk manga" data-dept={departmentId}>
 <SupplierPanelHeader current="overview" displayName={account.display_name} accountType={account.account_type} canMessage={!!relation} title={`Welcome, ${account.display_name || "supplier"}`} description={description}/>
 {submitted&&<p className="sr-alert" role="status">Application submitted for review.</p>}
 {failed&&<p className="sr-alert" role="alert">Update failed. Check your application before trying again.</p>}
 <div className="sw-focus">
  <section className="sw-titles" aria-labelledby="sw-titles-heading">
   <header><div><h2 id="sw-titles-heading">{workTitle}</h2><p>Manage your manuscripts and submissions.</p></div>{verified&&<Link className="sw-primary" href="/portal/supply?start=yes">+ Add a title</Link>}</header>
   {summary.error?<p role="alert">Work summary unavailable. <Link href="/portal/supply">Open your titles</Link> to check your records.</p>:<div className="sw-metrics"><Link href="/portal/supply?status=draft"><span>Drafts</span><strong>{fmt("drafts")}</strong><small>Continue editing →</small></Link><Link href="/portal/supply?status=submitted"><span>Submitted titles</span><strong>{fmt("submitted")}</strong><small>Review submissions →</small></Link></div>}
   <Link className="sw-text-link" href="/portal/supply">View all titles →</Link>
  </section>
  <section className="sw-attention" aria-labelledby="sw-attention-heading">
   <h2 id="sw-attention-heading">Activity</h2>
   <div className="sw-activity-row"><div><small>Department conversation</small><strong>{conversation.error?"Unavailable":unread?"Unread activity":relation?"Up to date":"Not started"}</strong>{statusTime&&<p>Last activity {statusTime} PHT</p>}</div>{relation&&<Link href="/portal/messages">Messages →</Link>}</div>
   {account.account_type!=="creator"&&<div className="sw-activity-row"><div><small>Supplier account</small><strong>{step.label}</strong>{!verified&&<p>{step.next}</p>}</div><Link href="/portal/application">{step.action} →</Link></div>}
  </section>
 </div><p className="sw-account">Sign-in: {user.email??"Unavailable"}</p></main>;
}
