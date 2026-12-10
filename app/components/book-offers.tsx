import {SaveItem} from "./saved-items";
import {BookOpen,BookMarked,ArrowRight} from "lucide-react";
import Link from "next/link";
import {createAdminClient} from "@/lib/supabase/admin";
import {displayTitle} from "@/lib/books/bookstore";
import {price,type BookOffer} from "@/lib/books/model";
export default async function BookOffers({search="",page=1,path="/portal",account}:{search?:string;page?:number;path?:string;account?:string}){
 const db=createAdminClient();
 const result=await db?.rpc("book_catalog",{p_query:search.slice(0,100),p_page:page});
 if(!result || result.error || !Array.isArray(result.data)) return <p role="status">Book offers could not be loaded.</p>;
 const entries=result.data as BookOffer[];
 const href=(n:number)=>path+"?"+new URLSearchParams({q:search,booksPage:String(n)});
 return <section className="sr-card ink-offers"><div className="ink-section-heading"><div><h2>Volumes for sale</h2><p>Choose an edition to see its details and purchase options.</p></div></div>
 {entries.length ? <ul className="sr-list edition-shelf">{entries.slice(0,24).map(e=><li key={e.edition_id} className="sr-list-item">
  <div className="ink-book-meta"><span className="ink-edition-type">{e.format==="digital"?<BookOpen size={15} aria-hidden="true"/>:<BookMarked size={15} aria-hidden="true"/>}{e.format==="digital"?"Digital":"Print"}</span><Link className="ink-record-title" href={'/portal/books/'+e.edition_id}>{displayTitle({title:e.title,demo:e.school_demo===true})} · Volume {e.volume_number}</Link>
  <small>{e.format==="digital"?"Digital edition":"Printed edition"}</small><strong className="ink-book-price">{price(e.item_net+e.unit_tax)}</strong>{e.shipping>0&&<small>+ {price(e.shipping)} delivery</small>}<Link className="ink-main-secondary" href={"/portal/books/"+e.edition_id}>View edition <ArrowRight size={15} aria-hidden="true"/></Link></div>
 {account&&<SaveItem account={account} kind="book" id={e.edition_id} title={displayTitle({title:e.title,demo:e.school_demo===true})+" · Volume "+e.volume_number} label={e.format==="digital"?"Digital edition":"Printed edition"}/>}
 </li>)}</ul> : <p>{search?"No book offers match this search.":"No editions are currently on sale."}</p>}
 {(page>1 || entries.length>24) && <nav className="sr-pages" aria-label="Book offer pages">{page>1 && <Link href={href(page-1)}>Previous</Link>}{entries.length>24 && <Link href={href(page+1)}>Next</Link>}</nav>}
 </section>;
}
