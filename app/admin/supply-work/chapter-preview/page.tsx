import Link from "next/link";
import {notFound} from "next/navigation";
import {requireAdmin} from "@/lib/auth/authorization";
import {previewQuery,previewHref} from "@/lib/portal/editorial-preview";
import {fetchEditorialPage} from "./read";
import "./preview.css";
export const dynamic="force-dynamic";
export default async function Page({searchParams}:{searchParams:Promise<Record<string,string|string[]|undefined>>}){
 await requireAdmin();
 const q=previewQuery(await searchParams);
 if(!q)notFound();
 const back="/admin/supply-work?"+new URLSearchParams({item:q.item,version:String(q.revision)});
 const r=await fetchEditorialPage(q);
 if(!r)return <main className="editorial-preview"><Link href={back}>Back to submission</Link><h1>Chapter unavailable</h1><p role="alert">The delivery, review permission or manifest changed, or this page could not be verified. Reopen the current submission.</p></main>;
 return <main className="editorial-preview">
  <nav aria-label="Breadcrumb"><Link href={back}>Back to submission</Link> / Editorial review</nav>
  <header><h1>{r.title}</h1><p>Revision {q.revision} · Chapter {r.chapter} · Page {r.page} of {r.pages}</p></header>
  <nav className="editorial-pagination" aria-label="Chapter pages">
   {r.page>1?<Link href={previewHref({...q,page:r.page-1})}>Previous page</Link>:<span/>}
   <span>{r.page} / {r.pages}</span>
   {r.page<r.pages?<Link href={previewHref({...q,page:r.page+1})}>Next page</Link>:<span/>}
  </nav>
  <section aria-label="Delivered chapter page" className="editorial-asset">
   {r.kind==="LIGHT_NOVEL"?<p className="editorial-text">{r.body}</p>:<><img src={previewHref(q,true)} alt={r.title+" — chapter "+r.chapter+", page "+r.page}/><p>If the image is unavailable, its private object or checksum could not be verified. Do not approve an unreadable page.</p></>}
  </section>
  <details><summary>Exact review evidence</summary><dl><dt>Delivery</dt><dd>{q.delivery}</dd><dt>Page SHA-256</dt><dd>{r.checksum}</dd><dt>Delivery manifest SHA-256</dt><dd>{r.manifest}</dd></dl></details>
  <p>Review all pages in every chapter before recording approval. Viewing this page does not approve or publish it.</p>
  <Link href={back}>Return to delivery and approval</Link>
 </main>;
}
