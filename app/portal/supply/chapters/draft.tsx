import Form from "next/form";
import Link from "@/app/components/workspace-link";
import SubmitButton from "@/app/components/feedback/submit-button";
import {createAdminClient} from "@/lib/supabase/admin";
import {integer,type SupplyDetail} from "@/lib/portal/supply-model";
import {saveAuthorPage} from "./actions";
import "./draft.css";
type Params=Record<string,string|string[]|undefined>;
export type DraftWorkspace={kind:"MANGA"|"LIGHT_NOVEL";head:number;editable:boolean;outline:{volume:number;chapter:number;saved:number;last_page:number}[];pages:number[];selected:{body:string|null;image:string|null;checksum:string}|null};
export default async function AuthorDraft({actor,item,params}:{actor:string;item:SupplyDetail;params:Params}){
 const volume=integer(params.volume,10000)??1,chapter=integer(params.chapter,100)??1,page=integer(params.pageNo,1000)??1;
 const db=createAdminClient();
 const r=await db?.rpc("author_draft_workspace",{p_actor:actor,p_item:item.id,p_volume:volume,p_chapter:chapter,p_page:page});
 const w:DraftWorkspace|null=r&&!r.error&&r.data&&Array.isArray(r.data.outline)&&Array.isArray(r.data.pages)?r.data:null;
 const base="/portal/supply?item="+item.id+"&section=content";
 const url=(v:number,c:number,p:number)=>base+"&volume="+v+"&chapter="+c+"&pageNo="+p;
 const edit=w?.editable&&item.revision===w.head&&item.state==="draft";
 const canSendRights=item.state==="draft";
 const supported=(item.fields.content_kind==="MANGA"&&item.fields.format==="pages")||(item.fields.content_kind==="LIGHT_NOVEL"&&item.fields.format==="text");
 const messages:Record<string,string>={saved:"Private page saved.",removed:"Private page removed.",changed:"This page changed. Open the latest page before editing.",locked:"This submitted version is read only. Open a new draft revision to edit.",invalid:"Check the file, text and page details.",limit:"This title has reached the private draft page limit.",error:"The page could not be saved. Try again."};
 const notice=typeof params.draft==="string"?messages[params.draft]:null;
 return <section className="draft-workspace" aria-labelledby="draft-title">
 <header><div><h3 id="draft-title">Prepare your content</h3><p>{item.state==="draft"?"Private draft — not visible to readers or editorial reviewers.":"Read-only prepared content. Authorized delivery is separate."}</p></div><span className="draft-mode">{edit?"Editable":"Read only"}</span></header>
 {notice&&<p role={params.draft==="saved"||params.draft==="removed"?"status":"alert"} className="sr-alert">{notice}</p>}
 {!supported?<div><p>Private preparation currently supports manga page images and light-novel text. Choose a supported format in Details.</p><Link className="supplier-create-title" href={"/portal/supply?item="+item.id+(item.state==="submitted"?"&revise=yes":"")}>Edit title details</Link></div>:!w?<p role="alert">Private content is unavailable. <Link href={base}>Retry</Link>.</p>:<>
 <section className="draft-section"><h4>Volumes &amp; chapters</h4>{w.outline.length>0?<ul className="draft-outline">{w.outline.map(x=><li key={x.volume+"/"+x.chapter}><Link href={url(x.volume,x.chapter,1)}>Volume {x.volume} · Chapter {x.chapter}</Link><span>{x.saved} saved / {x.last_page} numbered{x.saved!==x.last_page?" · gaps":""}</span></li>)}</ul>:<p>No pages yet. Select a volume, chapter and page to begin.</p>}
 <Form action="/portal/supply" scroll={false} className="draft-location"><input type="hidden" name="item" value={item.id}/><input type="hidden" name="section" value="content"/><label>Volume<input name="volume" type="number" min="1" max="10000" defaultValue={volume} required/></label><label>Chapter<input name="chapter" type="number" min="1" max="100" defaultValue={chapter} required/></label><label>Page<input name="pageNo" type="number" min="1" max="1000" defaultValue={page} required/></label><button type="submit">Open page</button></Form>
 <div className="draft-pages" aria-label="Saved pages">{w.pages.map(n=><Link key={n} href={url(volume,chapter,n)} aria-current={n===page?"page":undefined}>Page {n}</Link>)}{edit&&w.pages.length<1000&&<Link href={url(volume,chapter,Array.from({length:1000},(_,i)=>i+1).find(n=>!w.pages.includes(n))??1)}>+ New page</Link>}</div></section>
 <section className="draft-section"><h4>Volume {volume} · Chapter {chapter} · Page {page}</h4>
 {w.selected?.image&&<img className="draft-image" src={"/portal/supply/chapters/draft-image?"+new URLSearchParams({item:item.id,volume:String(volume),chapter:String(chapter),pageNo:String(page),digest:w.selected.checksum})} alt={"Saved draft page "+page}/>}
 {edit?<form action={saveAuthorPage} className="sp-form" key={volume+"/"+chapter+"/"+page+"/"+w.selected?.checksum}><input type="hidden" name="item" value={item.id}/><input type="hidden" name="head" value={w.head}/><input type="hidden" name="volume" value={volume}/><input type="hidden" name="chapter" value={chapter}/><input type="hidden" name="pageNo" value={page}/><input type="hidden" name="expected" value={w.selected?.checksum??""}/>
 {w.kind==="MANGA"?<label>{w.selected?"Replace page image":"Page image"} (PNG, JPEG or WebP, up to 768 KiB)<input name="image" type="file" accept="image/png,image/jpeg,image/webp" required/></label>:<label>Page text<textarea name="body" rows={10} maxLength={50000} defaultValue={w.selected?.body??""} required/></label>}
 <SubmitButton pendingLabel="Saving draft…">{w.selected?"Save page changes":"Save private page"}</SubmitButton></form>:w.selected?.body?<div className="draft-reading">{w.selected.body}</div>:!w.selected?.image?<p>No saved content at this page.</p>:null}
 {edit&&w.selected&&<form action={saveAuthorPage} className="draft-remove"><input type="hidden" name="item" value={item.id}/><input type="hidden" name="head" value={w.head}/><input type="hidden" name="volume" value={volume}/><input type="hidden" name="chapter" value={chapter}/><input type="hidden" name="pageNo" value={page}/><input type="hidden" name="expected" value={w.selected.checksum}/><input type="hidden" name="op" value="remove"/><label className="sp-check"><input type="checkbox" name="confirmRemove" required/>Confirm removal of this private page</label><button type="submit">Remove page</button></form>}
 </section>
 <div className="draft-next">{canSendRights?<Link className="supplier-create-title" href={"/portal/supply?item="+item.id+"&section=rights"}>Continue to publishing rights →</Link>:<Link className="supplier-create-title" href={"/portal/supply?item="+item.id}>View delivery and review status →</Link>}<p>Prepared pages are not published or sent automatically. You can deliver them without re-uploading when the editorial team opens permission.</p></div>
 </>}
 </section>;
}
