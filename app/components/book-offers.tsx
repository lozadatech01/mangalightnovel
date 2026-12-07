import {SaveItem} from "./saved-items";
import Link from "next/link";
import {createAdminClient} from "@/lib/supabase/admin";
import {price,type BookOffer} from "@/lib/books/model";
export default async function BookOffers({search="",page=1,path="/portal",account}:{search?:string;page?:number;path?:string;account?:string}){
 const db=createAdminClient();
 const result=await db?.rpc("book_catalog",{p_query:search.slice(0,100),p_page:page});
 if(!result || result.error || !Array.isArray(result.data)) return <p role="status">Book offers could not be loaded.</p>;
 const entries=result.data as BookOffer[];
 const href=(n:number)=>path+"?"+new URLSearchParams({q:search,booksPage:String(n)});
 return <section className="sr-card"><h2>Volumes for sale</h2>
 {entries.length ? <ul className="sr-list edition-shelf">{entries.slice(0,24).map(e=><li key={e.edition_id} className="sr-list-item">
  <div><Link className="sr-link" href={'/portal/books/'+e.edition_id}>{e.title}{e.school_demo&&!e.title.includes("[SCHOOL DEMO]")?" [SCHOOL DEMO]":""} · Volume {e.volume_number}</Link>
  <small>{e.format==="digital"?"Digital edition":"Printed edition"}{e.school_demo?" · Classroom simulation":""} · {price(e.item_net+e.unit_tax)}{e.shipping>0?" + "+price(e.shipping)+" delivery":""}</small></div>
 {account&&<SaveItem account={account} kind="book" id={e.edition_id} title={e.title+" · Volume "+e.volume_number} label={e.format==="digital"?"Digital edition":"Printed edition"}/>}
 </li>)}</ul> : <p>{search?"No book offers match this search.":"No editions are currently on sale."}</p>}
 {(page>1 || entries.length>24) && <nav className="sr-pages" aria-label="Book offer pages">{page>1 && <Link href={href(page-1)}>Previous</Link>}{entries.length>24 && <Link href={href(page+1)}>Next</Link>}</nav>}
 </section>;
}
