import {SaveItem} from "./saved-items";
import {WorkspaceEmpty} from "./workspace-heading";
import {ArrowLeft,ArrowRight,BookOpen,BookMarked,Check,Search} from "lucide-react";
import SchoolSamples from "./school-samples";
import Form from "next/form";
import SearchHistory from "./search-history";
import Link from "./workspace-link";
import {departmentId} from "@/lib/portal/config";
import {createAdminClient} from "@/lib/supabase/admin";
import {price} from "@/lib/books/model";
import {browseParams,bookstoreHref,kindLabel,formatLabel,displayTitle,type Title,type StoreResult,type Edition} from "@/lib/books/bookstore";
import "./reader-bookstore.css";
function BookJacket({title}:{title:Title}){
 return <div className="store-jacket" data-kind={title.kind} aria-hidden="true"><div className="store-jacket-inner"><span>LOXADA INK</span><BookOpen size={24} strokeWidth={1.3}/><strong>{displayTitle(title)}</strong><small>{kindLabel(title.kind)}</small></div></div>;
}
function Formats({title}:{title:Title}){return <div className="store-formats">{title.formats.map(f=><span key={f}>{formatLabel(f)}</span>)}</div>}
function TitleCard({title,href}:{title:Title;href:string}){
 return <Link className="store-title-card" href={href} aria-label={"View "+displayTitle(title)}>
  <BookJacket title={title}/><div className="store-title-body"><div><p className="store-meta">{kindLabel(title.kind)}{title.demo?" · Classroom demo":""}</p><h2>{displayTitle(title)}</h2><Formats title={title}/></div>
  <div><p className="store-count">{[title.volume_count?title.volume_count+" volume"+(title.volume_count===1?"":"s"):"",title.free_count?title.free_count+" free chapter"+(title.free_count===1?"":"s"):""].filter(Boolean).join(" · ")}</p>
  {title.owned&&<span className="store-owned"><Check size={15} aria-hidden="true"/>Digital access in your library</span>}
  {title.min_price!==null&&<p className="store-price"><small>From </small>{price(title.min_price)}</p>}
  <span className="store-card-action">View title <ArrowRight size={17} aria-hidden="true"/></span></div></div>
 </Link>;
}
function EditionRow({entry,account}:{entry:Edition;account:string}){
 const free=entry.format==="free",owned=entry.owned&&entry.format==="digital";
 const href=free?"/portal/read/"+entry.id:owned?(entry.read_id?"/portal/read/"+entry.read_id:"/portal/library"):"/portal/books/"+entry.id;
 return <article className="store-edition"><div className="store-edition-icon">{entry.format==="print"?<BookMarked size={23} aria-hidden="true"/>:<BookOpen size={23} aria-hidden="true"/>}</div><div className="store-edition-info"><h3>{free?"Chapter":"Volume"} {entry.position}</h3><p>{formatLabel(entry.format)}{entry.demo?" · Classroom demo":""}</p>{owned?<p className="store-owned"><Check size={15} aria-hidden="true"/>In your library</p>:free?<strong>Free</strong>:entry.price!==null?<><strong>{price(entry.price)}</strong>{entry.shipping>0&&<small> + {price(entry.shipping)} delivery</small>}</>:null}</div><div className="store-edition-actions"><Link className="store-primary" href={href}>{free?"Read chapter":owned?entry.read_id?"Start reading":"Open library":entry.format==="print"?"Buy printed copy":"Buy digital volume"}<ArrowRight size={16} aria-hidden="true"/></Link><SaveItem account={account} kind={free?"chapter":"book"} id={entry.id} title={entry.title+" · "+(free?"Chapter ":"Volume ")+entry.position} label={formatLabel(entry.format)}/></div></article>;
}
export default async function CustomerCatalog({id,query,page,booksPage,work,kind,format}:{id:string;displayName:string;query?:string;page?:string;booksPage?:string;work?:string;kind?:string;format?:string}){
 const p=browseParams(query,kind,format,work,page??booksPage);
 const response=await createAdminClient()?.rpc("reader_bookstore",{p_actor:id,p_query:p.q,p_kind:p.kind,p_format:p.format,p_page:p.page,p_work:p.work});
 const data:StoreResult|null=response&&!response.error&&Array.isArray(response.data?.titles)&&Array.isArray(response.data?.entries)?response.data:null;
 const base=bookstoreHref(p,null),retry=bookstoreHref(p,p.work,p.page);
 const rows=p.work?data?.entries:data?.titles;
 const filtered=!!p.q||p.kind!=="all"||p.format!=="all";
 return <main className="reader-store" data-dept={departmentId}>
 {p.work?<><Link className="store-back" href={base}><ArrowLeft size={17} aria-hidden="true"/>Back to Browse</Link>
 {!data?<WorkspaceEmpty error title="Title unavailable" description="Could not load this title. Please try again." href={retry} action="Try again"/>:!data.title?<WorkspaceEmpty kind="books" title="Title no longer available" description="Browse the current catalog for available books." href={base} action="Browse titles"/>:<>
 <header className="store-detail"><BookJacket title={data.title}/><div><p className="store-meta">{kindLabel(data.title.kind)}{data.title.demo?" · Classroom demo":""}</p><h1>{displayTitle(data.title)}</h1><Formats title={data.title}/>{data.title.demo&&<p className="store-muted">Classroom demonstration. No actual funds or physical delivery.</p>}<p className="store-muted">Select a volume or available chapter below.</p></div></header>
 <section className="store-editions" aria-labelledby="store-editions"><div className="store-section-head"><h2 id="store-editions">Volumes &amp; reading options</h2><p>Choose an edition to buy or read.</p></div>{data.entries.length?data.entries.slice(0,24).map(entry=><EditionRow key={entry.format+":"+entry.id} entry={entry} account={id}/>):<WorkspaceEmpty kind="books" title="No more editions" description="Return to the first page." href={bookstoreHref(p)} action="First page"/>}<p className="store-muted store-saved-note">Saved volumes and chapters appear in <Link href="/portal/library">Library</Link> on this browser.</p></section></>}</>:<>
 <header className="store-heading"><p className="store-meta">Loxada Ink · Bookstore</p><h1>Find your next story</h1></header>
 <section className="store-search-region" aria-label="Find a book"><Form action="/portal" className="store-search-form"><div className="store-search-line"><label className="store-search-field"><span className="sr-only">Search by title</span><Search size={22} aria-hidden="true"/><input type="search" name="q" placeholder="Search titles" defaultValue={p.q} maxLength={100}/></label><button className="store-primary" type="submit">Search</button></div><div className="store-filters"><label>Story type<select name="kind" defaultValue={p.kind}><option value="all">All stories</option><option value="MANGA">Manga</option><option value="LIGHT_NOVEL">Light novels</option></select></label><label>Reading format<select name="format" defaultValue={p.format}><option value="all">All formats</option><option value="digital">Digital</option><option value="print">Print</option><option value="free">Free reading</option></select></label>{filtered&&<Link className="store-reset" href="/portal">Clear filters</Link>}</div></Form><SearchHistory key={id} account={id} query={p.q}/></section>
 <section className="store-catalog" aria-labelledby="store-catalog"><div className="store-section-head"><h2 id="store-catalog">{filtered?"Search results":"Browse titles"}</h2>{p.q&&<p>Results for “{p.q}”</p>}</div>
 {!data?<WorkspaceEmpty error title="Bookstore unavailable" description="Could not load the catalog." href={retry} action="Try again"/>:!data.titles.length?<WorkspaceEmpty kind="search" title={p.page>1?"No more titles":filtered?"No matching titles":"No titles available"} description={filtered?"Try another search or change your filters.":"Check back for new releases."} href={filtered?"/portal":p.page>1?base:undefined} action={filtered?"Clear filters":"First page"}/>:<div className="store-grid">{data.titles.slice(0,24).map(t=><TitleCard key={t.work_id} title={t} href={bookstoreHref(p,t.work_id)}/>)}</div>}</section>
 {p.page===1&&p.kind==="all"&&(p.format==="all"||p.format==="free")&&<SchoolSamples search={p.q}/>}
 </>}
 {data&&rows&&(p.page>1||rows.length>24)&&<nav className="store-pages" aria-label={p.work?"Edition pages":"Title pages"}>{p.page>1&&<Link href={bookstoreHref(p,p.work,p.page-1)}>Previous</Link>}<span>Page {p.page}</span>{rows.length>24&&<Link href={bookstoreHref(p,p.work,p.page+1)}>Next</Link>}</nav>}
 </main>;
}
