import SavedItems,{SaveItem} from "./saved-items";
import CustomerActivity from "./customer-activity";
import SchoolSamples from "./school-samples";
import BookOffers from "./book-offers";
import BookNavigation from "./book-navigation";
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


  return <main className="sr-shell sp-panel press-library reader-browse" data-dept={departmentId}>
    <header className="sr-top">
      <div><div className="press-wordmark">Loxada <i>Ink</i></div><h1>{catalogConfig.title}</h1><p>{displayName}</p></div>
      
    </header>
    <BookNavigation current="Browse"/>
<section className="sr-card" aria-label="Find books">      <Form action="/portal" className="sr-filter">
        <label>Search by title<input type="search" name="q" defaultValue={search} maxLength={100} /></label>
        <button type="submit">Search</button>
        {search ? <Link className="sr-link" href="/portal">Clear search</Link> : null}
      </Form></section><SearchHistory key={id} account={id} query={search}/>
    <div className="reader-catalog"><CustomerActivity/><div className="reader-shelves">
    <SavedItems key={id} account={id} heading="Reading list" kinds={["book","chapter"]}/><BookOffers account={id} search={search} page={pageNumber(booksPage)}/>
    {current===1&&<SchoolSamples search={search}/>}
    <section className="sr-card" aria-labelledby="browse">
      <h2 id="browse">{catalogConfig.label}</h2>

      {!data ? <p className="sr-alert" role="status">{catalogConfig.error}</p>
        : !items.length ? <p role="status">{current > 1 ? "There are no more results." : search ? "No matching results." : catalogConfig.empty}</p> : null}
      <ul className="sr-list">{items.map(entry => <li key={entry.id} className="sr-list-item">
        <div><strong><Link className="sr-link" href={`/portal/read/${entry.id}`}>{entry.title}</Link></strong><small>{entry.label}{entry.price !== undefined ? " · " + pesos.format(entry.price/100) : ""}</small></div>

        <SaveItem account={id} kind="chapter" id={entry.id} title={entry.title} label={entry.label}/>
      </li>)}</ul>
      {data && (current > 1 || canAdvance) ? <nav className="sr-pages" aria-label="Catalog pages">
        {current > 1 ? <Link href={pageHref(current - 1)}>Previous</Link> : null}
        <span>Page {current}</span>
        {canAdvance ? <Link href={pageHref(current + 1)}>Next</Link> : null}
      </nav> : null}
    </section></div></div>
  </main>;
}
