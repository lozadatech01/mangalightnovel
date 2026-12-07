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
 const entries=r?.data as Entry[]|null;
 return <main className="sr-shell press-library"><h1>Library</h1><BookNavigation current="Library"/><SavedItems key={user.id} account={user.id} heading="Saved chapters and books" kinds={["chapter","book"]}/>
 <div className="chapter-shelf">{!entries?<p role="alert">Your library could not be loaded.</p>:!entries.length?<p>No purchased volumes on this page.</p>:entries.slice(0,24).map(e=><article className="sr-card" key={e.edition_id}><h2>{e.title} · Volume {e.volume_number}</h2>
 {e.chapters?.length?<ul>{e.chapters.map(c=><li key={c.id}><Link className="sr-link" href={'/portal/read/'+c.id}>Chapter {c.position}</Link> <SaveItem account={user.id} kind="chapter" id={c.id} title={e.title+" · Chapter "+c.position} label={"Volume "+e.volume_number}/></li>)}</ul>:<p>Reading access is unavailable. <Link href="/portal/orders">View purchase history</Link></p>}</article>)}</div>
 <nav className="sr-pages">{page>1&&<Link href={'?page='+(page-1)}>Previous</Link>}{entries&&entries.length>24&&<Link href={'?page='+(page+1)}>Next</Link>}</nav></main>;
}
