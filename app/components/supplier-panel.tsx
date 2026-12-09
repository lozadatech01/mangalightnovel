import Link from "@/app/components/workspace-link";
import {WorkspaceHeading} from "./workspace-heading";
import {ArrowRight,FileText,BookOpen,Mail,Plus} from "lucide-react";
import {redirect} from "next/navigation";
import SupplierPanelHeader from "@/app/components/supplier-panel-header";
import type {requirePortal} from "@/lib/auth/authorization";
import {departmentId,supplierWorkPanelName} from "@/lib/portal/config";
import {readSupplierConversation} from "@/lib/portal/supplier-panel";
import {hasUnreadSupplierActivity} from "@/lib/portal/supplier-panel-state";
import "./supplier-workdesk.css";
type Identity=Awaited<ReturnType<typeof requirePortal>>;
const timeFormat=new Intl.DateTimeFormat("en-PH",{dateStyle:"medium",timeStyle:"short",timeZone:"Asia/Manila"});
export default async function SupplierPanel({identity,description,submitted,failed}:{identity:Identity;description:string;submitted:boolean;failed:boolean}){
 const {account,user,db}=identity;
 const [application,conversation,summary]=await Promise.all([db.from("supplier_applications").select("status").eq("user_id",user.id).maybeSingle(),readSupplierConversation(identity),db.rpc("manga_supplier_overview")]);
 const relation=conversation.data,unread=hasUnreadSupplierActivity(relation);
 const verified=!application.error&&application.data?.status==="verified";
 if(!verified)redirect("/portal/application");
 const raw:Record<string,unknown>=!summary.error&&summary.data&&typeof summary.data==="object"&&!Array.isArray(summary.data)?summary.data:{};
 const fmt=(key:string)=>typeof raw[key]==="number"&&Number.isSafeInteger(raw[key])&&(raw[key] as number)>=0?(raw[key] as number).toLocaleString("en-PH"):"—";
 const workTitle=supplierWorkPanelName(account.account_type)??"Titles & manuscripts";
 const statusTime=typeof relation?.last_message_at==="string"&&Number.isFinite(Date.parse(relation.last_message_at))?timeFormat.format(new Date(relation.last_message_at)):null;
 return <main className="sr-shell sp-panel supplier-desk manga ink-main" data-dept={departmentId}>
 <WorkspaceHeading eyebrow={account.account_type==="publisher"?"Publisher workspace":"Author workspace"} title={`Welcome, ${account.display_name || "supplier"}`} description={account.account_type==="publisher"?"Manage catalog offers and keep track of department requests.":"Continue your manuscripts and follow editorial activity."}/>
 {submitted&&<p className="sr-alert" role="status">Application submitted for review.</p>}
 {failed&&<p className="sr-alert" role="alert">Update failed. Check your application before trying again.</p>}
 <div className="sw-focus">
  <section className="sw-titles" aria-labelledby="sw-titles-heading">
   <header className="sw-titles-header"><div><h2 id="sw-titles-heading">{workTitle}</h2><p>{account.account_type==="publisher"?"Manage your catalog offers and publishing submissions.":"Manage your manuscripts and submissions."}</p></div><Link className="sw-new-title" href="/portal/supply?start=yes"><Plus size={17} aria-hidden="true"/> New title</Link></header>
   {summary.error?<p role="alert">Work summary unavailable. <Link href="/portal/supply">Open your titles</Link> to check your records.</p>:<div className="sw-metrics"><Link href="/portal/supply?status=draft"><span><FileText size={18} aria-hidden="true"/> Drafts</span><strong>{fmt("drafts")}</strong><small>Continue editing →</small></Link><Link href="/portal/supply?status=submitted"><span><BookOpen size={18} aria-hidden="true"/> Submitted titles</span><strong>{fmt("submitted")}</strong><small>Review submissions →</small></Link></div>}
   <Link className="sw-text-link" href="/portal/supply">View all titles →</Link>
  </section>
  <section className="sw-attention" aria-labelledby="sw-attention-heading">
   <h2 id="sw-attention-heading">Activity</h2>
   <div className="sw-activity-row"><div><small><Mail size={16} aria-hidden="true"/> Department conversation</small><strong>{conversation.error?"Unavailable":unread?"Unread activity":relation?"Up to date":"Not started"}</strong>{statusTime&&<p>Last activity {statusTime} PHT</p>}</div>{relation&&<Link className="ink-main-secondary" href="/portal/messages">Messages <ArrowRight size={16} aria-hidden="true"/></Link>}</div>

  </section>
 </div></main>;
}
