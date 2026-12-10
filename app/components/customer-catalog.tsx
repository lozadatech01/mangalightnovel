import {SaveItem,Wishlist} from "./saved-items";
import BookJacket from "./book-jacket";
import {WorkspaceEmpty} from "./workspace-heading";
import {ArrowLeft,ArrowRight,BookOpen,BookMarked,Check,Bookmark} from "lucide-react";
import SchoolSamples from "./school-samples";
import StoreFilters from "./store-filters";
import SearchHistory from "./search-history";
import Link from "./workspace-link";
import {departmentId} from "@/lib/portal/config";
import {createAdminClient} from "@/lib/supabase/admin";
import {price} from "@/lib/books/model";
import {browseParams,bookstoreHref,kindLabel,formatLabel,genreLabel,displayTitle,canWishlistEdition,filterDescription,priceVaries,type Title,type StoreResult,type Edition} from "@/lib/books/bookstore";
import "./reader-bookstore.css";
function Formats({title}:{title:Title}){return <div className="store-formats">{title.formats.map(f=><span key={f}>{formatLabel(f)}</span>)}</div>}
function TitleCard({title,href,showDemo}:{title:Title;href:string;showDemo:boolean}){
 return <Link className="store-title-card" href={href} aria-label={"View "+displayTitle(title)+(showDemo&&title.demo?", classroom demo":"")}>
  <BookJacket title={title}/>
  <div className="store-title-body"><h2 title={displayTitle(title)}>{displayTitle(title)}</h2>
  <p className="store-title-meta">{[kindLabel(title.kind),...title.formats.map(formatLabel)].join(" · ")}{showDemo&&title.demo?" · Demo":""}</p>
  {title.min_price!==null?<p className="store-price">{priceVaries(title)&&<small>From </small>}{price(title.min_price)}</p>:title.free_count>0?<p className="store-price">Free reading</p>:null}
  {title.owned&&<span className="store-owned"><Check size={15} aria-hidden="true"/>In your library</span>}
  </div>
 </Link>;
}
function EditionRow({entry,account,publicView=false}:{entry:Edition;account:string;publicView?:boolean}){
 const free=entry.format==="free",owned=entry.owned&&entry.format==="digital";
 const href=free?"/portal/read/"+entry.id:owned?(entry.read_id?"/portal/read/"+entry.read_id:"/portal/library"):"/portal/books/"+entry.id;
 return <article className="store-edition"><div className="store-edition-icon">{entry.format==="print"?<BookMarked size={23} aria-hidden="true"/>:<BookOpen size={23} aria-hidden="true"/>}</div><div className="store-edition-info"><h3>{free?"Chapter":"Volume"} {entry.position}</h3><p>{formatLabel(entry.format)}{entry.demo?" · Classroom demo":""}</p>{owned?<p className="store-owned"><Check size={15} aria-hidden="true"/>In your library</p>:free?<strong>Free</strong>:entry.price!==null?<><strong>{price(entry.price)}</strong>{entry.shipping>0&&<small> + {price(entry.shipping)} delivery</small>}</>:null}</div><div className="store-edition-actions"><Link className="store-primary" href={publicView?"/login":href}>{publicView?"Sign in to purchase":free?"Read chapter":owned?entry.read_id?"Start reading":"Open library":entry.format==="print"?"Buy printed copy":"Buy digital volume"}<ArrowRight size={16} aria-hidden="true"/></Link>{!publicView&&canWishlistEdition(entry)&&<SaveItem account={account} kind="book" id={entry.id} title={displayTitle(entry)+" · Volume "+entry.position} label={formatLabel(entry.format)} wishlist/>}</div></article>;
}
export default async function CustomerCatalog({id,query,page,booksPage,work,kind,format,genre,view,demoAccount=false,sample,chapter,publicView=false}:{id:string;displayName:string;query?:string;page?:string;booksPage?:string;work?:string;kind?:string;format?:string;genre?:string;view?:string;demoAccount?:boolean;sample?:string;chapter?:string;publicView?:boolean}){
 const p=browseParams(query,kind,format,work,page??booksPage,genre);
 const route=publicView?"/books":"/portal";
 const url=(workId:string|null=p.work,n=1)=>bookstoreHref(p,workId,n,route);
 if(!publicView&&view==="wishlist")return <main className="reader-store" data-dept={departmentId}><Link className="store-back" href={bookstoreHref(p,null)}><ArrowLeft size={17} aria-hidden="true"/>Back to Browse</Link><header className="store-heading"><h1>Wishlist</h1></header><Wishlist account={id}/></main>;
 if(view==="samples"&&demoAccount)return <main className="reader-store" data-dept={departmentId}><Link className="store-back" href={bookstoreHref(p,null)}><ArrowLeft size={17} aria-hidden="true"/>Back to Browse</Link><SchoolSamples search={p.q} sampleId={sample} chapter={chapter}/></main>;
 const samplesHref="/portal?view=samples"+(p.q?"&q="+encodeURIComponent(p.q):"");
 const wishlistHref=bookstoreHref(p,null)+(bookstoreHref(p,null).includes("?")?"&":"?")+"view=wishlist";
 const args={p_query:p.q,p_kind:p.kind,p_format:p.format,p_page:p.page,p_work:p.work,p_genre:p.genre};
 const db=createAdminClient();
 const response=publicView?await db?.rpc("public_bookstore_genre",args):await db?.rpc("reader_bookstore_genre",{p_actor:id,...args});
 const data:StoreResult|null=response&&!response.error&&Array.isArray(response.data?.titles)&&Array.isArray(response.data?.entries)?response.data:null;
 const base=url(null),retry=url(p.work,p.page);
 const rows=p.work?data?.entries:data?.titles;
 const filtered=!!p.q||p.kind!=="all"||p.format!=="all"||p.genre!=="all";
 const displayed=data?.titles.slice(0,24)??[];
 const allDemo=displayed.length>0&&displayed.every(t=>t.demo);
 return <main className={"reader-store"+(publicView?" public-store":"")} data-dept={departmentId}>
 {publicView&&<header className="public-store-nav"><Link href="/books" className="public-store-brand">MangaLightnovel</Link><Link className="store-wishlist-link" href="/login">Sign in</Link></header>}
 {p.work?<><div className="store-heading-row"><Link className="store-back" href={base}><ArrowLeft size={17} aria-hidden="true"/>Back to Browse</Link>{!publicView&&<Link className="store-wishlist-link" href={wishlistHref}><Bookmark size={18} aria-hidden="true"/>Wishlist</Link>}</div>
 {!data?<WorkspaceEmpty error title="Title unavailable" description="Could not load this title. Please try again." href={retry} action="Try again"/>:!data.title?<WorkspaceEmpty kind="books" title="Title no longer available" description="Browse the current catalog for available books." href={base} action="Browse titles"/>:<>
 <header className="store-detail"><BookJacket title={data.title}/><div><p className="store-meta">{kindLabel(data.title.kind)}{data.title.demo?" · Classroom demo":""}</p><h1>{displayTitle(data.title)}</h1><Formats title={data.title}/>{!!data.title.genres?.length&&<p className="store-detail-genres">{data.title.genres.map(genreLabel).join(" · ")}</p>}{data.title.demo&&<p className="store-muted">Classroom demonstration. No actual funds or physical delivery.</p>}<p className="store-muted">Select a volume or available chapter below.</p></div></header>
 <section className="store-editions" aria-labelledby="store-editions"><div className="store-section-head"><h2 id="store-editions">Volumes &amp; reading options</h2><p>Choose an edition to buy or read.</p></div>{data.entries.length?data.entries.slice(0,24).map(entry=><EditionRow key={entry.format+":"+entry.id} entry={entry} account={id} publicView={publicView}/>):<WorkspaceEmpty kind="books" title="No more editions" description="Return to the first page." href={url()} action="First page"/>}</section></>}</>:<>
 <header className="store-heading store-heading-row"><h1 className="store-browse-heading">Browse</h1>{!publicView&&<div className="store-heading-actions">{demoAccount&&<Link className="store-wishlist-link" href={samplesHref}>Sample reading</Link>}<Link className="store-wishlist-link" href={wishlistHref}><Bookmark size={18} aria-hidden="true"/>Wishlist</Link></div>}</header>
 <section className="store-search-region" aria-label="Find a book"><StoreFilters query={p.q} kind={p.kind} format={p.format} genre={p.genre} page={p.page} route={route} publicView={publicView}/>{!publicView&&<SearchHistory key={id} account={id} query={p.q} kind={p.kind} format={p.format} genre={p.genre}/>}</section>
 <section className="store-catalog" aria-label={filtered?"Search results":"Book catalog"}>{filtered&&data&&displayed.length>0&&<p className="store-result-count" role="status" aria-live="polite">{data.titles.length>24?"24+ matching titles":displayed.length+" matching "+(displayed.length===1?"title":"titles")} · {filterDescription(p)}</p>}{allDemo&&<p className="store-demo-notice">Classroom demo · No real payments or physical delivery.</p>}
 {!data?<WorkspaceEmpty error title="Bookstore unavailable" description="Could not load the catalog." href={retry} action="Try again"/>:!data.titles.length?<WorkspaceEmpty kind="search" title={p.page>1?"No more titles":filtered?"No matching titles":"No titles available"} description={filtered?"Try another search or change your filters.":"Check back for new releases."} href={filtered?route:p.page>1?base:undefined} action={filtered?"Clear filters":"First page"}/>:<div className="store-grid">{displayed.map(t=><TitleCard key={t.work_id} title={t} href={url(t.work_id)} showDemo={!allDemo}/>)}</div>}</section>
 </>}
 {data&&rows&&(p.page>1||rows.length>24)&&<nav className="store-pages" aria-label={p.work?"Edition pages":"Title pages"}>{p.page>1&&<Link href={url(p.work,p.page-1)}>Previous</Link>}<span>Page {p.page}</span>{rows.length>24&&<Link href={url(p.work,p.page+1)}>Next</Link>}</nav>}
 </main>;
}
