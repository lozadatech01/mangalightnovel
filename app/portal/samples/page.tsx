import Link from "next/link";
import { notFound } from "next/navigation";
import { requirePortal } from "@/lib/auth/authorization";
import { createClient } from "@/lib/supabase/server";

type Sample = {
  id: string;
  title: string;
  summary: string;
  content: { chapters: { title: string; text: string }[] };
};

export default async function Samples({ searchParams }: { searchParams: Promise<{ q?: string }> }) {
  const { user, account } = await requirePortal();
  if (account.account_type !== "reader" || user.app_metadata.loxada_demo !== true) notFound();

  const params = await searchParams;
  const query = typeof params.q === "string" ? params.q.trim().slice(0, 100) : "";
  const db = await createClient();
  const { data, error } = await db.rpc("school_customer_samples", { p_query: query });
  const samples: Sample[] | null = !error && Array.isArray(data) ? data : null;

  return <main className="sr-shell press-library">
    <header className="sr-top"><h1>Classroom reading samples</h1><Link href="/portal">Back to books</Link></header>
    {query && <p><Link href="/portal/samples">See all reading samples</Link></p>}
    {!samples ? <p role="alert">Reading samples could not load.</p>
      : samples.length === 0 ? <p>No reading samples match this selection.</p>
      : samples.map(sample => <article className="sr-card" key={sample.id}>
        <h2>{sample.title}</h2>
        <p>{sample.summary}</p>
        {sample.content.chapters.map((chapter, index) =>
          <details key={index}><summary>Chapter {index + 1} · {chapter.title}</summary>
            {chapter.text.split(/\n\n+/).map((paragraph, part) => <p key={part}>{paragraph}</p>)}
          </details>
        )}
      </article>)}
  </main>;
}
