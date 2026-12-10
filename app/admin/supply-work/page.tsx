import Link from "next/link";
import DigitalRelease from "./digital-release";
import DigitalWorkflow from "./digital-workflow";
import "./licensing-workspace.css";
import SubmitButton from "@/app/components/feedback/submit-button";
import { qualifySupply, requestSupplyClarification } from "@/app/actions/supply-work";
import { requireAdmin } from "@/lib/auth/authorization";
import { accountLabels, departmentId } from "@/lib/portal/config";
import { displayValue, formatReceiptDate, inputText, integer, optionalId, type ReviewRead } from "@/lib/portal/supply-model";
import { profiles } from "@/lib/portal/supply-profiles";
import { createAdminClient } from "@/lib/supabase/admin";

export const metadata = { title: "Supply submissions" };
const path = "/admin/supply-work";
const notices: Record<string, string> = {
  saved: "Qualification decision recorded.",
  "feedback-saved": "Clarification request recorded.",
  "feedback-invalid": "Enter a clarification between 5 and 1,500 characters.",
  changed: "The application or qualification changed. Read the current record and try again.",
  invalid: "Enter an evidence reference and a written assessment.",
  denied: "This qualification is unavailable to your account.",
  unavailable: "The decision could not be recorded. Try again.",
};
type Params = Record<string, string | string[] | undefined>;

export default async function SupplyReviewPage({ searchParams }: { searchParams: Promise<Params> }) {
  const staff = await requireAdmin();
  const params = await searchParams;
  const qualification = params.view === "qualification";
  const releases = params.view === "release";
  const page = integer(params.page, 100000) ?? 1;
  const id = optionalId(params.item);
  const version = integer(params.version, 2147483647);
  const db = createAdminClient();
  const result = await db?.rpc("supplier_work_review_list", { p_staff: staff.id, p_item: id, p_version: version, p_page: page });
  const work: ReviewRead | null = result?.error ? null : result?.data ?? null;
  const profile = work?.selected ? profiles[work.selected.supplier_role] : null;
  const count = qualification ? work?.supplierApplications.length : work?.submissions.length;
  const nav = path + "?view=" + (qualification ? "qualification" : "submissions");
  const notice = notices[inputText(params.result)];

  return <main className="sr-shell" data-dept={departmentId}>
    <header className="ink-main-heading"><div><p className="ink-eyebrow">{qualification?"Suppliers":"Publishing"}</p><h1>{qualification?"Supply qualification":releases?"Digital releases":"Publishing rights"}</h1><p className="ink-main-description">{qualification?"Review supplier capacity and representation.":releases?"Release approved editions.":"Review title permissions, delivery and publication."}</p></div></header>
    <nav className="sp-nav sp-subnav" aria-label="Title intake">
      <Link href={path} aria-current={!qualification && !releases ? "page" : undefined}>Submitted titles</Link>
      <Link href={path + "?view=qualification"} aria-current={qualification ? "page" : undefined}>Supply qualification</Link>
      <Link href={path + "?view=release"} aria-current={releases ? "page" : undefined}>Digital releases</Link>
    </nav>
    {notice ? <p role="status" className="sr-alert">{notice}</p> : null}
    {releases ? <DigitalRelease actor={staff.id} result=""/> : !work ? <p className="sr-alert">Supply submissions are temporarily unavailable.</p>
      : qualification ? <section className="sr-card">
        <h2>Supply qualification</h2>
        <p>Review the exact application and the evidence for the supplier’s representation and capacity before recording an intake qualification.</p>
        {work.supplierApplications.length ? work.supplierApplications.slice(0,25).map(application => <details key={application.id} className="mt-4">
          <summary>{application.display_name} · {accountLabels[application.account_type]} · {application.qualification_id ? "Qualified for intake" : "Needs qualification"}</summary>
          <p className="sr-note">Application revision from {formatReceiptDate(application.updated_at)} PHT</p>
          <Link className="sr-link" href={"/admin/onboarding/" + application.id}>Open supplier application</Link>
          <form className="sp-form" action={qualifySupply}>
            <input type="hidden" name="application" value={application.id} />
            <input type="hidden" name="applicationRevision" value={application.updated_at} />
            {application.qualification_id ? <>
              <input type="hidden" name="revoke" value={application.qualification_id} />
              <button>Revoke supply qualification</button>
            </> : <>
              <label>Protected evidence reference<input name="evidence" minLength={3} maxLength={240} required /></label>
              <label>Qualification assessment<textarea name="assessment" minLength={10} maxLength={1500} rows={3} required /></label>
              <label className="sp-check"><input type="checkbox" required name="confirmed" value="yes" />
                I independently verified the current representation, capability and applicable qualification evidence.
              </label>
              <button>Record qualification</button>
            </>}
          </form>
        </details>) : <p>No verified supplier applications are eligible for a qualification review.</p>}
      </section> : id ? <section className="licensing-workspace">
        <Link className="licensing-back" href={path}>← Submitted titles</Link>
        {work.selected && profile ? <>
          <header className="licensing-heading"><div><h2>{work.selected.title}</h2><p>{accountLabels[work.selected.supplier_role]} · Version {work.selected.revision} · {formatReceiptDate(work.selected.recordedAt)} PHT</p></div><span className="licensing-state">{work.selected.current?"Current submission":"Historical version"}</span></header>
          {work.selected.feedback&&<div className="sr-alert"><strong>Awaiting supplier clarification</strong><p>{work.selected.feedback}</p></div>}
          <section className="sr-card licensing-evidence"><h3>Submitted rights and edition</h3>
          <dl className="sr-facts">{profile.fields.map(field => <div key={field.key}>
            <dt>{field.label}</dt>
            <dd className="sp-statement">{field.choices?.[String(work.selected!.fields[field.key])]
              ?? (displayValue(field, work.selected!.fields[field.key]) || "Not provided")}</dd>
          </div>)}</dl>
          <Link className="licensing-back" href={"/admin/onboarding/" + work.selected.applicationId}>View supplier application →</Link></section>
          <DigitalWorkflow item={work.selected.id} revision={work.selected.revision} result={inputText(params.workflow)}/>
          <DigitalRelease actor={staff.id} item={work.selected.id} revision={work.selected.revision} result={inputText(params.release)}/>
          {!work.selected.feedback && work.selected.current ? <details className="sr-card licensing-secondary"><summary>Request clarification from supplier</summary><form action={requestSupplyClarification} className="sp-form">
              <input type="hidden" name="item" value={work.selected.id} />
              <input type="hidden" name="version" value={work.selected.revision} />
              <label>Clarification needed<textarea name="feedback" minLength={5} maxLength={1500} rows={3} required /></label>
              <SubmitButton pendingLabel="Sending request…">Send clarification request</SubmitButton>
            </form></details> : null}
        </> : <p>This submission version is unavailable.</p>}
      </section> : <section className="ink-main-section">
        <div className="ink-section-heading"><div><h2>Submitted titles</h2><p>Choose a title to review its current submission and next action.</p></div></div>
        {work.submissions.length ? <ul className="sr-list">{work.submissions.slice(0,25).map(item => <li className="sr-list-item ink-queue-row" key={item.id + "/" + item.revision}>
          <div><strong>{item.title}</strong><small>{item.display_name} · {accountLabels[item.supplier_role]} · Version {item.revision} · {formatReceiptDate(item.recorded_at)} PHT</small></div><Link className="ink-main-secondary" href={`${path}?item=${item.id}&version=${item.revision}`}>Review submission →</Link>
        </li>)}</ul> : <p>No supply submissions have been received.</p>}
      </section>}
    {!releases && !id && (page > 1 || (count ?? 0) > 25) ? <nav className="sr-pages" aria-label="Supply review pages">
      {page > 1 ? <Link href={nav + "&page=" + (page - 1)}>Previous</Link> : null}
      <span>Page {page}</span>
      {(count ?? 0) > 25 ? <Link href={nav + "&page=" + (page + 1)}>Next</Link> : null}
    </nav> : null}
  </main>;
}
