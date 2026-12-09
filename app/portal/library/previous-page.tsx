import CustomerActivity from "@/app/components/customer-activity";
import {WorkspaceHeading,WorkspaceEmpty} from "@/app/components/workspace-heading";
import {BookOpen,ArrowRight} from "lucide-react";
import SavedItems,{SaveItem} from "@/app/components/saved-items";
import Link from "next/link";
import {redirect} from "next/navigation";
import {requirePortal} from "@/lib/auth/authorization";
import {createAdminClient} from "@/lib/supabase/admin";
import BookNavigation from "@/app/components/book-navigation";
import {pageNumber} from "@/lib/books/model";
type Entry={edition_id:string;title:string;volume_number:number;chapters:{id:string;position:number}[]|null};
export default async function Library({searchParams}:{searchParams:Promise<{page?:string}>}){
 const {user,account}=await requirePortal();if(account.account_type!=="reader") redirect("/portal");
 const page=pageNumber((await searchParams).page);
 const r=await createAdminClient()?.rpc("book_library",{p_actor:user.id,p_page:page});
 const entries=!r?.error&&Array.isArray(r?.data)?r.data as Entry[]:null;
 return <main className="sr-shell press-library ink-main reader-library"><WorkspaceHeading title="My library" eyebrow="Your books" description="Read your purchased digital volumes and find stories saved for later." href="/portal" action="Browse books"/><section className="ink-main-section"><div className="ink-section-heading"><div><h2>Purchased volumes</h2><p>Open a chapter to start reading.</p></div></div>
 {!entries?<WorkspaceEmpty error title="Library unavailable" description="Your purchased books could not be loaded." href={"/portal/library?page="+page} action="Try again"/>:!entries.length?<WorkspaceEmpty kind="books" title={page===1?"Your bookshelf is empty":"No volumes on this page"} description="Purchased digital editions appear here once reading access is available." href="/portal" action="Browse books"/>:<div className="chapter-shelf">{entries.slice(0,24).map(e=><article className="ink-library-card" key={e.edition_id}><BookOpen size={25} aria-hidden="true"/><div><h2>{e.title}</h2><p className="ink-main-muted">Volume {e.volume_number} · {e.chapters?.length??0} chapters</p></div>{e.chapters?.length?<><Link className="ink-main-primary" href={"/portal/read/"+e.chapters[0].id}>Read chapter {e.chapters[0].position}<ArrowRight size={16} aria-hidden="true"/></Link><details><summary>All chapters</summary><ul className="ink-record-list">{e.chapters.map(c=><li key={c.id}><Link href={"/portal/read/"+c.id}>Chapter {c.position}</Link><SaveItem account={user.id} kind="chapter" id={c.id} title={e.title+" · Chapter "+c.position} label={"Volume "+e.volume_number}/></li>)}</ul></details></>:<><p>Reading access is unavailable.</p><Link className="ink-main-secondary" href="/portal/orders">View purchase history</Link></>}</article>)}</div>}
 {(page>1||(entries?.length??0)>24)&&<nav className="sr-pages" aria-label="Library pages">{page>1&&<Link href={"?page="+(page-1)}>Previous</Link>}<span>Page {page}</span>{(entries?.length??0)>24&&<Link href={"?page="+(page+1)}>Next</Link>}</nav>}</section>
 <section className="ink-main-section"><SavedItems key={user.id} account={user.id} heading="Saved chapters and books" kinds={["chapter","book"]}/></section><details className="ink-quiet-disclosure"><summary>Reading and order activity</summary><CustomerActivity/></details></main>;
}
