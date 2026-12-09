import Link from "next/link";
import { createAdminClient } from "@/lib/supabase/admin";
import SubmitButton from "@/app/components/feedback/submit-button";
import { publishDigitalOffer } from "./release-action";

type Release = {
  id: string;
  item: string;
  revision: number;
  title: string;
  number: number;
  chapters: number;
  total_centavos: number;
  starts: string;
  ends: string;
  state: "ready" | "published" | "expired" | "changed";
};
const currency = new Intl.NumberFormat("en-PH", { style: "currency", currency: "PHP" });
const manila = new Intl.DateTimeFormat("en-PH", { dateStyle: "medium", timeStyle: "short", timeZone: "Asia/Manila" });
const stateLabel = { ready: "Approved for release", published: "Release recorded", expired: "Approval expired or withdrawn", changed: "Submission changed" };

export default async function DigitalRelease({ actor, item, revision, result }: {
  actor: string; item?: string; revision?: number; result: string;
}) {
  const response = await createAdminClient()?.rpc("book_release_options", { p_actor: actor, p_item: item ?? null, p_revision: revision ?? null });
  const options: Release[] | null = !response?.error && Array.isArray(response?.data) ? response.data : null;
  const actionable=options?.some(option=>option.state==="ready");
  return <details className="sr-card licensing-secondary" open={!item || result || actionable ? true : undefined}>
    <summary>{actionable?"Ready to publish":"Digital release record"}</summary>
    {result === "published" && <p role="status">The offer and its chapters were registered together. Sale dates control when it appears in the catalog.</p>}
    {result === "failed" && <p role="alert">The offer could not be released. Check the approval, current submission, and delivered chapter files.</p>}
    {!options ? <p>Release information is unavailable.</p> :
      options.length === 0 ? <p>{item ? "No release approval is assigned to you for this version." : "You have no assigned digital releases."} The rights and finance reviewers must record approval for the exact terms and delivered chapters.</p> :
        options.map(option => <section key={option.id} className="sr-card">
          <h3>{option.title} · Volume {option.number}</h3>
          <p>{stateLabel[option.state]} · {currency.format(option.total_centavos / 100)} · {option.chapters} chapters</p>
          <p>{manila.format(new Date(option.starts))} through {manila.format(new Date(option.ends))} PHT</p>
          {!item && <Link href={"/admin/supply-work?" + new URLSearchParams({ item: option.item, version: String(option.revision) })}>Review submission</Link>}
          {item && option.state === "ready" && <form action={publishDigitalOffer}>
            <input type="hidden" name="item" value={item}/>
            <input type="hidden" name="revision" value={revision}/>
            <input type="hidden" name="approval" value={option.id}/>
            <SubmitButton className="licensing-primary" pendingLabel="Publishing digital offer…">Publish approved offer</SubmitButton>
          </form>}
        </section>)}
  </details>;
}
