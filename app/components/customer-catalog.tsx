import {SaveItem} from "./saved-items";
import {WorkspaceHeading,WorkspaceEmpty} from "./workspace-heading";
import {Search} from "lucide-react";

import SchoolSamples from "./school-samples";
import BookOffers from "./book-offers";

import {pageNumber} from "@/lib/books/model";
import Form from "next/form";
import SearchHistory from "./search-history";
import Link from "next/link";
import { departmentId } from "@/lib/portal/config";
import { catalogConfig } from "@/lib/portal/customer-config";
import { createAdminClient } from "@/lib/supabase/admin";

type Listing = { id: string; title: string; label: string; price?: number; available?: number };
type Result = { items: Listing[]; access: { state: "active" | "inactive" | "unavailable"; endsAt?: string } | null };

const pesos = new Intl.NumberFormat("en-PH", { style: "currency", currency: "PHP" });


export default async function CustomerCatalog({ id, displayName, query, page, booksPage }: { id: string; displayName: string; query?: string; page?: string; booksPage?:string }) {
  const search = typeof query === "string" ? query.trim().slice(0,100) : "";
  const requested = typeof page === "string" && /^\d{1,6}$/.test(page) ? Number(page) : 1;
  const current = Math.max(1, Math.min(100000, requested));
  const client = createAdminClient();
  const response = await client?.rpc("department_customer_catalog", { p_actor: id, p_query: search, p_page: current });
  const data: Result | null = response?.error || !Array.isArray(response?.data?.items) ? null : response.data;
  const items = data?.items.slice(0,24) ?? [];
  const canAdvance = (data?.items.length ?? 0) > 24;
  const pageHref = (pageNumber: number) => "/portal?" + new URLSearchParams({ q: search, page: String(pageNumber) });


  return <main className="sr-shell press-library reader-browse ink-main" data-dept={departmentId}>
    <WorkspaceHeading title="Find your next story" eyebrow="Loxada Ink · Bookstore" description="Discover manga and light novels in digital and printed editions." href="/portal/library" action="My library"/>
    <div className="ink-search-region"><Form action="/portal" className="ink-search"><label className="sr-only" htmlFor="book-search">Search by title</label><Search size={21} aria-hidden="true"/><input id="book-search" type="search" name="q" placeholder="Search for a manga or light novel…" defaultValue={search} maxLength={100}/><button type="submit" className="ink-main-primary">Search</button></Form>{search&&<p className="ink-search-caption">Results for <strong>{search}</strong> · <Link href="/portal">Clear search</Link></p>}<details className="ink-quiet-disclosure"><summary>Recent searches</summary><SearchHistory key={id} account={id} query={search}/></details></div>
    <div className="ink-reader-sections">
      <BookOffers account={id} search={search} page={pageNumber(booksPage)}/>
      <section className="ink-main-section" aria-labelledby="browse"><div className="ink-section-heading"><div><h2 id="browse">{catalogConfig.label}</h2><p>Discover available chapter entries.</p></div></div>
      {!data?<WorkspaceEmpty error title="Catalog unavailable" description={catalogConfig.error} href={pageHref(current)} action="Try again"/>:!items.length?<WorkspaceEmpty kind="search" title={current>1?"No more results":search?"No matching chapters":"No chapters listed yet"} description={search?"Try a different title or clear the search.":catalogConfig.empty}/>:<ul className="ink-record-list">{items.map(entry=><li key={entry.id}><div><Link className="ink-record-title" href={"/portal/read/"+entry.id}>{entry.title}</Link><p>{entry.label}{entry.price!==undefined?" · "+pesos.format(entry.price/100):""}</p></div><SaveItem account={id} kind="chapter" id={entry.id} title={entry.title} label={entry.label}/></li>)}</ul>}
      {data&&(current>1||canAdvance)&&<nav className="sr-pages" aria-label="Catalog pages">{current>1&&<Link href={pageHref(current-1)}>Previous</Link>}<span>Page {current}</span>{canAdvance&&<Link href={pageHref(current+1)}>Next</Link>}</nav>}</section>
      {current===1&&<SchoolSamples search={search}/>}
    </div>
  </main>;
}
