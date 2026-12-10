import {displayRecordTitle} from "@/lib/books/bookstore";
import {creatorDetailsComplete,creatorDraftSection} from "@/lib/portal/creator-intake";
import {WorkspaceHeading,WorkspaceEmpty} from "@/app/components/workspace-heading";
import type {TitleLifecycle,TitleFilter} from "@/lib/portal/title-lifecycle";
import ChapterForms from "./chapters/forms";
import AuthorDraft from "./chapters/draft";
import VersionHistory from "./version-history";
import {ArrowLeft,Check,LockKeyhole} from "lucide-react";
import "./title-workspace.css";
import "@/app/components/supplier-workdesk.css";
import { applicationStep } from "@/lib/portal/supplier-panel-state";
import { randomUUID } from "node:crypto";
import Link from "next/link";
import { redirect } from "next/navigation";
import SupplierPanelHeader from "@/app/components/supplier-panel-header";
import SupplyForm from "@/app/components/supply-work-form";
import SupplyRecordList from "@/app/components/supply-record-list";
import { requireSupplierPortal } from "@/lib/auth/authorization";
import { departmentId, supplierWorkPanelName } from "@/lib/portal/config";
import { displayValue, formatReceiptDate, integer, optionalId, supplyFieldsForStep, supplyLabel, type SupplyRead } from "@/lib/portal/supply-model";
import { profiles } from "@/lib/portal/supply-profiles";
import { createAdminClient } from "@/lib/supabase/admin";

export const metadata = { title: "Supplier work" };
const panel = "/portal/supply";
type Params = Record<string, string | string[] | undefined>;

export default async function SupplierWorkPage({ searchParams }: { searchParams: Promise<Params> }) {
  const { user, account, db } = await requireSupplierPortal(true);
  const title = supplierWorkPanelName(account.account_type);
  const profile = profiles[account.account_type];
  if (!title || !profile) redirect("/portal");

  const params = await searchParams;
  if (params.view === "activity") redirect(panel);
  const itemId = optionalId(params.item);
  const requestedInvite = optionalId(params.invitation);
  const page = integer(params.page, 100000) ?? 1;
  const requestedVersion = integer(params.version, 2147483647);
  const service = createAdminClient();
  const [application,result] = await Promise.all([
    db.from("supplier_applications").select("status").eq("user_id",user.id).maybeSingle(),
    service?.rpc("supplier_work_read", {
    p_actor: user.id, p_item: itemId, p_version: requestedVersion, p_page: page,
  })
  ]);
  const step=applicationStep(application.data?.status??null,Boolean(application.error));
  const work: SupplyRead | null = result?.error ? null : result?.data ?? null;
  const item = work?.selected ?? null;
  const invitation = work?.invitations.find(entry => entry.id === requestedInvite);
  const start = params.start === "yes" && work?.hasApplication && (!profile.invited || invitation);
  const creator = account.account_type === "creator";
  const canSubmit = creator || Boolean(work?.qualified);
  const detailsComplete=!!item&&creator&&creatorDetailsComplete(item.title,item.fields);
  const autoSection=creator&&item?.state==="draft"&&item.revision===item.head&&!params.section&&params.revise!=="yes"?creatorDraftSection(item.title,item.fields):null;
  const contentStep = creator && detailsComplete && (params.section==="content"||autoSection==="content");
  const deliveryStep=creator&&item?.state==="submitted"&&(params.section==="delivery"||(!params.section&&params.revise!=="yes"));
  const titleStep = creator ? params.section === "rights" && (detailsComplete||item?.state==="submitted") ? "rights" : "details" : undefined;
  const editable = work?.hasApplication && item?.writable && item.revision === item.head;

  const currentCreator=creator&&item&&item.revision===item.head;
  const editionSummary = item && titleStep === "rights" ? supplyFieldsForStep(profile.fields, "details")
    .map(field => field.choices?.[String(item.fields[field.key])] ?? displayValue(field, item.fields[field.key]))
    .filter(Boolean).join(" · ") : null;
  const listing=!itemId&&!start&&work?.items.length?await db.rpc("manga_my_title_lifecycle",{p_items:work.items.slice(0,25).map(x=>x.id)}):null;
  const lifecycle:TitleLifecycle[]=listing&&!listing.error&&Array.isArray(listing.data)?listing.data:[];
  const initialFilter:TitleFilter=params.status==="draft"||params.status==="submitted"||params.status==="progress"||params.status==="published"?params.status:"all";
  const notice = params.notice === "draft" ? "Draft saved." : params.notice === "submit" ? profile.receipt + "." : null;

  return (
    <main className={"sr-shell sp-panel"+(creator&&item?" author-title-workspace":!itemId&&!start?" ink-main supplier-index":"")} data-dept={departmentId}>
      {!itemId&&!start?<WorkspaceHeading eyebrow={creator?"Author workspace":"Publisher workspace"} title={title} description={creator?"Manage your manuscripts and follow publishing progress.":"Manage catalog titles and supply submissions."} action={work?.hasApplication&&!profile.invited&&application.data?.status==="verified"?"Add a title":undefined} href={panel+"?start=yes"}/>:!(creator&&item)&&<SupplierPanelHeader current="supply" displayName={account.display_name} accountType={account.account_type} title={title} />}
      {!itemId && !start && application.data?.status!=="verified" && <section className="sr-card"><h2>{step.label}</h2>
        <p>{step.next}</p><Link className="sr-link" href="/portal/application">{step.action}</Link></section>}
      {!work ? <p role="alert" className="sr-alert">Supplier work is temporarily unavailable. <Link href={panel}>Retry</Link></p>
        : <>
          {notice ? <p role="status" className="sr-alert">{notice}</p> : null}
          {work.hasApplication && !canSubmit && !profile.invited ? <p className="sr-alert">You can save drafts. Department staff must verify your supply qualification before you can submit.</p> : null}
          {itemId && !item ? <p className="sr-alert">This version is unavailable. <Link className="sr-link" href={panel}>Back to {profile.primary.toLowerCase()}</Link></p> : null}
          {!itemId && requestedInvite && !invitation ? <p className="sr-alert">This invitation is unavailable.</p> : null}
          {item ? <section className={creator?"author-title-frame":"sr-card"}>
            {creator?<header className="author-title-head"><Link className="author-back" href={panel}><ArrowLeft size={16} aria-hidden="true"/> My titles</Link><div className="author-title-line"><h1>{displayRecordTitle(item.title)}</h1><span className="author-state"><LockKeyhole size={14} aria-hidden="true"/>{item.revision!==item.head?"Historical version "+item.revision:item.state==="draft"?"Private draft":"Submitted"}</span></div></header>:<><Link className="sr-link" href={panel}>Back to {profile.primary.toLowerCase()}</Link><h2 className="mt-3">{displayRecordTitle(item.title)}</h2><p className="sr-note">{supplyLabel(item.state)} · Version {item.revision}</p></>}
            {params.agreement==="saved"&&<p role="status" className="sr-alert">Agreement response recorded.</p>}{params.agreement==="error"&&<p role="alert" className="sr-alert">Could not record the response. Check the current proposal and try again.</p>}
            {params.asset==="saved" ? <p role="status">Page received.</p> : params.asset==="invalid" ? <p role="alert">Page could not be saved. Check the file and selected page.</p> : null}
            {typeof params.prepared==="string"&&/^\d{1,2}$/.test(params.prepared)&&<p role="status">{Number(params.prepared)>0?params.prepared+" prepared page(s) delivered. Use Send prepared pages again if more remain.":"No matching undelivered prepared pages were found."}</p>}
            {params.prepared==="error"&&<p role="alert">Could not deliver the prepared pages. Check that permission is current and retry.</p>}
            {item.state==="submitted"&&!creator ? <ChapterForms reader={user.id} item={item.id} revision={item.revision} current={item.head===item.revision}/> : null}
            {item.feedback ? <section className="sr-alert sp-statement"><strong>Changes requested by editorial</strong><p>{item.feedback}</p>{editable&&item.state==="submitted"&&params.revise!=="yes"&&<Link className="supplier-create-title" href={panel+"?item="+item.id+"&revise=yes"+(creator?"&section=rights":"")}>Revise submission</Link>}</section> : null}
            {currentCreator&&<nav className="author-steps" aria-label="Title preparation steps">
              {([{label:"Details",section:"details",active:!deliveryStep&&!contentStep&&titleStep==="details",complete:detailsComplete},{label:"Content",section:"content",active:contentStep,complete:false},{label:"Publishing rights",section:"rights",active:!deliveryStep&&!contentStep&&titleStep==="rights",complete:item.state==="submitted"},{label:"Delivery & release",section:"delivery",active:deliveryStep,complete:false}]).map((s,i)=>(s.section==="delivery"&&item.state==="draft"||!detailsComplete&&(s.section==="content"||s.section==="rights")&&item.state==="draft")?<span key={s.section} className="author-step locked"><LockKeyhole size={16} aria-hidden="true"/><span>{s.label}</span><small>{s.section==="delivery"?"After review":"Complete details first"}</small></span>:<Link key={s.section} className={"author-step"+(s.active?" active":"")} href={panel+"?item="+item.id+"&section="+s.section} aria-current={s.active?"step":undefined}><span className="author-step-number">{s.complete&&!s.active?<Check size={15} aria-hidden="true"/>:i+1}</span><span>{s.label}</span>{s.active&&<small>Current step</small>}</Link>)}
            </nav>}
            {deliveryStep?<><ChapterForms reader={user.id} item={item.id} revision={item.revision} current={item.head===item.revision} creator={true}/>{editable&&<details><summary>Need to revise this submission?</summary><p>Creating a new draft does not alter the previous submission or already delivered pages. Any changed release must go through review.</p><Link className="sr-link" href={panel+"?item="+item.id+"&section=details&revise=yes"}>Create a new draft revision</Link></details>}</>:currentCreator&&contentStep?<AuthorDraft actor={user.id} item={item} params={params}/>:editable && (item.state === "draft" || params.revise === "yes") ? <>
              {item.state === "submitted" ? <p>Save a new version. The submitted version stays in the department’s review history.</p> : null}
              {titleStep ? <>
                
                {titleStep === "rights" ? <>
                  {editionSummary ? <p className="sr-note">{editionSummary}</p> : null}
                  <p className="sr-note">Request permission for this edition. Your prepared manuscript stays private.</p>
                </> : null}
              </> : null}
              <SupplyForm key={item.id + "/" + item.revision + "/" + titleStep} profile={profile} item={item.id} invitation={item.invitation}
                revision={item.head} title={item.title} values={item.fields} canSubmit={canSubmit} titleStep={titleStep} savedDraft={item.state==="draft"} />
            </> : <>
              {creator&&<p className="sr-note">Submitted version · Read only</p>}
              <dl className="sr-facts">{(creator?supplyFieldsForStep(profile.fields,titleStep):profile.fields).flatMap(field => item.fields[field.key] === undefined ? [] : [
                <div key={field.key}><dt>{field.label}</dt><dd className="sp-statement">{field.choices?.[String(item.fields[field.key])] ?? displayValue(field, item.fields[field.key])}</dd></div>,
              ])}</dl>
              {editable ? <Link className="sr-link" href={`${panel}?item=${item.id}&revise=yes${creator?"&section="+titleStep:""}`}>Create a new draft revision</Link> : null}
              {item.revision !== item.head ? <Link className="sr-link" href={`${panel}?item=${item.id}`}>Open latest version</Link> : null}
              {!item.writable ? <p className="sr-note">This invitation is no longer open to changes.</p> : null}
            </>}
            <VersionHistory key={item.id+"/"+item.head} item={item.id} head={item.head} viewed={item.revision} versions={item.versions.map(v=>({...v,label:supplyLabel(v.state),recorded:formatReceiptDate(v.date)+" PHT"}))}/>
          </section> : start ? <section className="sr-card">
            <Link className="sr-link" href={panel}>Back to {profile.primary.toLowerCase()}</Link>
            <h2 className="mt-3">Add a title</h2>
            {invitation ? <><p>{invitation.title} · Brief version {invitation.revision}</p><p className="sp-statement">{invitation.scope}</p></> : null}
            <p className="sr-note">{creator ? "Start with the basics. Saving creates a private draft."
              : "Use approved evidence references in these fields. Keep protected files and personal details in their authorized source."}</p>
            <SupplyForm profile={profile} item={randomUUID()} invitation={invitation?.id ?? null} revision={0} title="" values={{}}
              canSubmit={canSubmit} titleStep={creator ? "details" : undefined} />
          </section> : <section className="ink-main-section">
            {profile.invited ? <>
              <h3 className="mt-3">Open invitations</h3>
              {work.invitations.length ? <ul className="sr-list">{work.invitations.map(entry => <li className="sr-list-item" key={entry.id}>
                <div><strong>{entry.title}</strong><small>Brief version {entry.revision} · Closes {formatReceiptDate(entry.expiresAt)} PHT</small></div>
                <Link className="sr-link" href={`${panel}?start=yes&invitation=${entry.id}`}>Open brief</Link>
              </li>)}</ul> : <p>No open invitations. Proposals require a department invitation for an approved brief.</p>}
            </> : null}

            {work.items.length ? <SupplyRecordList key={String(params.status??"all")} initialStatus={initialFilter} items={work.items} lifecycle={lifecycle} creator={creator} paginated={page>1||work.items.length>25}/> : <WorkspaceEmpty kind="books" title="No titles yet" description={profile.invited?"Open an eligible invitation to submit a title.":"Start a title and save your work as a private draft."} href={!profile.invited&&work.hasApplication&&application.data?.status==="verified"?panel+"?start=yes":undefined} action="Add a title"/>}
            {page > 1 || work.items.length > 25 ? <nav className="sr-pages" aria-label="Supplier record pages">
              {page > 1 ? <Link href={panel + "?page=" + (page - 1)}>Previous</Link> : null}
              <span>Page {page}</span>
              {work.items.length > 25 ? <Link href={panel + "?page=" + (page + 1)}>Next</Link> : null}
            </nav> : null}
          </section>}
        </>}
    </main>
  );
}
