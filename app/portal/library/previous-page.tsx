import {WorkspaceEmpty} from "@/app/components/workspace-heading";
import {BookOpen,ArrowRight,Bookmark,Check,LockKeyhole} from "lucide-react";
import SavedItems from "@/app/components/saved-items";
import Link from "@/app/components/workspace-link";
import {redirect} from "next/navigation";
import {requirePortal} from "@/lib/auth/authorization";
import {createAdminClient} from "@/lib/supabase/admin";
import {pageNumber} from "@/lib/books/model";
import {displayTitle,kindLabel} from "@/lib/books/bookstore";
import {readingAction,chapterLabel,libraryState,stateLabel,states,type LibraryEntry,type LibraryResult} from "@/lib/books/library";
import "@/app/components/reader-bookstore.css";
import "./reader-library.css";
function LibraryBook({entry:e}:{entry:LibraryEntry}){
 const action=readingAction(e);
 return <article className="library-book">
 <div className="library-book-overview">
 <div className="store-jacket" data-kind={e.kind} aria-hidden="true"><div className="store-jacket-inner"><span>LOXADA INK</span><BookOpen size={24} strokeWidth={1.3}/><strong>{displayTitle(e)}</strong><small>{kindLabel(e.kind)}</small></div></div>
 <div className="library-book-info"><p className="store-meta">{kindLabel(e.kind)}{e.demo?" · Classroom demo":""}</p><h2>{displayTitle(e)}</h2><p className="store-muted">Volume {e.volume_number} · {e.chapter_count} {e.chapter_count===1?"chapter":"chapters"}</p>
 <div className="library-progress"><div><span>{stateLabel[e.state]}</span><span>{e.completed_count}/{e.chapter_count} chapters completed</span></div>{e.chapter_count>0&&<progress aria-label={displayTitle(e)+" chapter completion"} value={e.completed_count} max={e.chapter_count}/>}</div>
 {action?<div className="library-next"><Link className="store-primary" prefetch={false} href={"/portal/read/"+action.chapter.id+"?open=1"}>{action.label}<ArrowRight size={17} aria-hidden="true"/></Link><small>{action.detail}</small></div>:<p className="library-unavailable"><LockKeyhole size={16} aria-hidden="true"/>Reading access unavailable. <Link href="/portal/order-support">Get support</Link></p>}</div>
 </div>
 {e.chapters.length>0&&<div className="library-chapters"><h3>Chapters</h3><ul>{e.chapters.map(c=><li key={c.id}>{c.available?<Link prefetch={false} href={"/portal/read/"+c.id+"?open=1"} className="library-chapter-link"><span>Chapter {c.position}</span><span className="library-chapter-state">{c.checkpoint?.completed&&<Check size={15} aria-hidden="true"/>}{chapterLabel(c)}</span><ArrowRight size={16} aria-hidden="true"/></Link>:<div className="library-chapter-link" aria-disabled="true"><span>Chapter {c.position}</span><span className="library-chapter-state">{chapterLabel(c)}</span><LockKeyhole size={16} aria-hidden="true"/></div>}</li>)}</ul></div>}
 </article>;
}
export default async function Library({searchParams}:{searchParams:Promise<{page?:string;state?:string;view?:string}>}){
 const {user,account}=await requirePortal();if(account.account_type!=="reader")redirect("/portal");
 const p=await searchParams,saved=p.view==="saved",state=libraryState(p.state),page=pageNumber(p.page);
 const href=(s:string=state,n=1)=>"/portal/library"+(s==="all"&&n===1?"":"?"+new URLSearchParams({...(s!=="all"?{state:s}:{}),...(n>1?{page:String(n)}:{})}));
 const r=saved?null:await createAdminClient()?.rpc("reader_library_workspace",{p_actor:user.id,p_state:state,p_page:page});
 const data:LibraryResult|null=r&&!r.error&&Array.isArray(r.data?.entries)&&r.data?.counts?r.data:null;
 return <main className="reader-store library-workspace"><header className="store-heading"><h1>My library</h1></header>
 <nav className="library-tabs" aria-label="Library sections"><Link href="/portal/library" aria-current={!saved?"page":undefined}><BookOpen size={18} aria-hidden="true"/>My books</Link><Link href="/portal/library?view=saved" aria-current={saved?"page":undefined}><Bookmark size={18} aria-hidden="true"/>Saved</Link></nav>
 {saved?<SavedItems account={user.id} heading="Saved for later" kinds={["chapter","book"]} standalone/>:!data?<WorkspaceEmpty error title="Library unavailable" description="Your books could not be loaded." href={href(state,page)} action="Try again"/>:<>
 {data.counts.all>0&&<nav className="library-filters" aria-label="Reading status">{states.filter(s=>s!=="unavailable"||data.counts.unavailable>0||state==="unavailable").map(s=><Link key={s} href={href(s)} scroll={false} aria-current={s===state?"page":undefined}>{stateLabel[s]} <span>{data.counts[s]}</span></Link>)}</nav>}
 <section className="library-shelf" aria-label="Your digital books">{data.entries.length?data.entries.slice(0,24).map(e=><LibraryBook key={e.edition_id} entry={e}/>):<WorkspaceEmpty kind="books" title={data.counts.all===0?"Your bookshelf is empty":page>1?"No more books":"No books in this category"} description={data.counts.all===0?"Purchased digital editions appear here when reading access is available.":"Choose another reading status."} href={data.counts.all===0?"/portal":"/portal/library"} action={data.counts.all===0?"Browse books":"All books"}/>}</section>
 {(page>1||data.entries.length>24)&&<nav className="store-pages" aria-label="Library pages">{page>1&&<Link href={href(state,page-1)}>Previous</Link>}<span>Page {page}</span>{data.entries.length>24&&<Link href={href(state,page+1)}>Next</Link>}</nav>}
 </>}
 </main>;
}
