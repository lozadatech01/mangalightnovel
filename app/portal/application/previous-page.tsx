import {redirect} from "next/navigation";
import Link from "@/app/components/workspace-link";
import RefreshApplication from "./refresh-application";
import {CheckCircle2,Clock3,AlertCircle,LockKeyhole,PencilLine,ArrowRight,MessageCircle} from "lucide-react";
import "./application.css";
import SupplierPanelHeader from "@/app/components/supplier-panel-header";
import SubmitButton from "@/app/admin/components/submit-button";
import {submitSupplierApplication} from "@/app/actions/onboarding";
import {requireSupplierPortal} from "@/lib/auth/authorization";
import {departmentId,isSupplier} from "@/lib/portal/config";
import {readSupplierConversation} from "@/lib/portal/supplier-panel";
import {applicationStep} from "@/lib/portal/supplier-panel-state";

export const metadata={title:"Supplier application"};
const errors:Record<string,string>={
 invalid:"Check your application details and confirmation before submitting.",
 database:"The application could not be saved. Please try again.",
 locked:"The application can no longer be edited at its current review stage.",
};
export default async function SupplierApplicationPage({searchParams}:{searchParams:Promise<{error?:string;notice?:string}>}){
 const identity=await requireSupplierPortal();
 const {user,account,db}=identity;
 const kind=account.account_type;
 if(!isSupplier(kind))redirect("/portal");
 const [p,result,conversation]=await Promise.all([
  searchParams,db.from("supplier_applications").select("status,legal_name,organization_name,contact_email,capability_statement,reviewer_feedback").eq("user_id",user.id).maybeSingle(),
  readSupplierConversation(identity)
 ]);
 const app=result.error?null:result.data;
 const step=applicationStep(app?.status??null,!!result.error);
 const verified=!result.error&&app?.status==="verified";
 const pending=!result.error&&app?.status==="pending";
 const tone=verified?"verified":pending?"pending":step.editable?"edit":"attention";
 const StatusIcon=verified?CheckCircle2:pending?Clock3:step.editable?PencilLine:AlertCircle;
 return <main className="sr-shell sp-panel application-workspace" data-dept={departmentId}>
  <SupplierPanelHeader current="application" displayName={account.display_name} accountType={kind}
   canMessage={!!conversation.data} title={kind==="creator"?"Author application":"Publisher application"} description={step.editable?"Complete your one-time supplier onboarding for editorial review.":"View your qualification record and the department’s decision."}/>
  {p.error?<p className="sr-alert" role="alert">{Object.hasOwn(errors,p.error)?errors[p.error]:"The application could not be updated."}</p>:null}
  {p.notice==="submitted"?<p className="sr-alert" role="status">Application submitted. The department will review it.</p>:null}
  <div className="application-stack">
   <section className="application-status" data-tone={tone} aria-labelledby="application-status-title">
    <div className="application-status-main"><StatusIcon className="application-status-icon" size={26} aria-hidden="true"/><div><p className="application-eyebrow">Application status</p><h2 id="application-status-title">{step.label}</h2><p>{verified?"No further application action is required.":step.next}</p></div></div>
    {!verified&&kind==="creator"&&<div className="application-mode">1. Account confirmed · 2. Author details · 3. Editorial approval</div>}
    {verified&&<div className="application-actions"><Link className="application-primary" href="/portal/supply">Go to my titles <ArrowRight size={18} aria-hidden="true"/></Link>{conversation.data&&<Link className="application-secondary" href="/portal/messages"><MessageCircle size={18} aria-hidden="true"/> Message editorial team</Link>}</div>}
    {!verified&&!step.editable&&!result.error&&<div className="application-actions">{pending&&<RefreshApplication/>}{conversation.data&&<Link className="application-secondary" href="/portal/messages"><MessageCircle size={18} aria-hidden="true"/> Message editorial team</Link>}</div>}
    {result.error&&<p role="alert">Your application could not be loaded. <Link className="sr-link" href="/portal/application">Try again</Link>.</p>}
   </section>
   {app?.reviewer_feedback&&<section className="application-feedback" aria-labelledby="application-feedback-title"><h2 id="application-feedback-title">Editorial feedback</h2><p className="sp-statement">{app.reviewer_feedback}</p></section>}
   {step.editable?<section className="sr-card application-edit" aria-labelledby="application-edit-title"><header><div><h2 id="application-edit-title">{app?"Update your application":"Complete your application"}</h2><p>Enter your details below, then submit for review.</p></div><span className="application-mode"><PencilLine size={16} aria-hidden="true"/> Editable form</span></header>
   <form className="sp-form" action={submitSupplierApplication}>
           <label>{kind==="creator"?"Your legal name":"Authorized representative"}
            <input name="legal_name" minLength={2} maxLength={160} defaultValue={app?.legal_name??""} required/></label>
           <label>{kind==="creator"?"Organization (optional)":"Publishing company (optional)"}
            <input name="organization_name" minLength={2} maxLength={160} defaultValue={app?.organization_name??""}/></label>
           <label>Contact email
            <input name="contact_email" type="email" maxLength={254} defaultValue={app?.contact_email??user.email??""} required/></label>
           <label>{kind==="creator"?"Tell us about your writing and work":"Tell us about the catalog and rights you represent"}
            <textarea name="capability_statement" rows={5} minLength={20} maxLength={3000} defaultValue={app?.capability_statement??""} required/></label>
           <label className="sp-check"><input type="checkbox" name="affirmed" required/> I confirm these details are accurate and understand that proof of identity and rights may be requested.</label>
           <SubmitButton label={app?"Resubmit updated details":"Submit application for review"} pendingLabel="Submitting…"/>

          </form></section>:app?<section className="application-record" aria-labelledby="application-record-title"><header><div><h2 id="application-record-title">Submitted application</h2><p>These are the details you sent for review.</p></div><span className="application-mode"><LockKeyhole size={16} aria-hidden="true"/> Read only</span></header>
    <dl className="application-facts"><div><dt>Applicant name</dt><dd>{app.legal_name}</dd></div><div><dt>Organization</dt><dd>{app.organization_name??"Not provided"}</dd></div><div><dt>Contact email</dt><dd>{app.contact_email}</dd></div><div className="application-full"><dt>{kind==="creator"?"Writing background and work":"Catalog and rights"}</dt><dd className="sp-statement">{app.capability_statement}</dd></div></dl>
    {verified&&conversation.data&&<p className="application-record-note">Need to correct a detail? <Link href="/portal/messages">Contact the editorial team</Link>.</p>}
   </section>:null}
   <p className="application-footnote">Individual titles still require separate publishing approval.</p>
  </div>
 </main>;
}
