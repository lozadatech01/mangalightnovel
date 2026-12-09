import Form from "next/form";
import Link from "@/app/components/workspace-link";
import {BookOpen,FileText,Plus,LockKeyhole,ArrowRight,CheckCircle2,ChevronRight} from "lucide-react";
import {createAdminClient} from "@/lib/supabase/admin";
import {integer,type SupplyDetail} from "@/lib/portal/supply-model";
import {saveAuthorPage} from "./actions";
import DraftPageEditor from "./draft-page-editor";
import ManuscriptImporter from "./manuscript-importer";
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
 const edit=!!w?.editable&&item.revision===w.head&&item.state==="draft";
 const supported=(item.fields.content_kind==="MANGA"&&item.fields.format==="pages")||(item.fields.content_kind==="LIGHT_NOVEL"&&item.fields.format==="text");
 const messages:Record<string,string>={saved:"Page saved privately.",removed:"Page removed.",changed:"This page changed. Open the latest page before editing.",locked:"This submission is read only. Create a new draft revision to edit.",invalid:"Check the file or text and try again.",file_missing:"Choose an image before saving.",file_size:"The image exceeds the upload limit. Choose a smaller image.",file_decode:"This image could not be read. Use a valid PNG, JPEG or WebP within 16 megapixels.",storage_error:"The image could not be stored. Your existing draft was not changed. Try again.",load_error:"The draft could not be loaded. Refresh and retry.",text_invalid:"Enter between 1 and 50,000 characters.",validation_error:"The server could not validate this page. Refresh and try again.",save_error:"The page save could not be confirmed. Refresh to check your saved page before retrying.",limit:"This title has reached the draft page limit.",error:"The page could not be saved. Try again."};
 const notice=typeof params.draft==="string"?messages[params.draft]:null;
 const success=params.draft==="saved"||params.draft==="removed";
 const total=w?.outline.reduce((n,x)=>n+x.saved,0)??0;
 const outline=w?[...w.outline]:[];
 if(!outline.some(x=>x.volume===volume&&x.chapter===chapter))outline.push({volume,chapter,saved:0,last_page:0});
 outline.sort((a,b)=>a.volume-b.volume||a.chapter-b.chapter);
 const volumes=[...new Set(outline.map(x=>x.volume))];
 const nextPage=w?Array.from({length:1000},(_,i)=>i+1).find(n=>!w.pages.includes(n)&&n!==page):undefined;
 const nextChapter=Array.from({length:100},(_,i)=>i+1).find(n=>!outline.some(x=>x.volume===volume&&x.chapter===n));
 const nextVolume=Array.from({length:10000},(_,i)=>i+1).find(n=>!volumes.includes(n));
 const savedImage=w?.selected?.image?"/portal/supply/chapters/draft-image?"+new URLSearchParams({item:item.id,volume:String(volume),chapter:String(chapter),pageNo:String(page),digest:w.selected.checksum}):null;
 return <section className="draft-workspace" aria-labelledby="draft-title">
 <header className="draft-heading"><div><h2 id="draft-title">Content studio</h2><p>{edit?"Prepare your manuscript privately.":"Review your prepared manuscript."}</p></div><span className="draft-private"><LockKeyhole size={15} aria-hidden="true"/>{edit?"Only you can see this":"Read only"}</span></header>
 {notice&&<p role={success?"status":"alert"} className={"draft-notice"+(success?" success":"")}>{success&&<CheckCircle2 size={18} aria-hidden="true"/>}{notice}</p>}
 {!supported?<div><p>Choose manga page images or light-novel text in Details.</p><Link className="draft-secondary" href={"/portal/supply?item="+item.id+(item.state==="submitted"?"&revise=yes":"")}>Edit title details</Link></div>:!w?<p role="alert">Private content is unavailable. <Link href={base}>Retry</Link>.</p>:<>
 {edit&&<ManuscriptImporter key={[item.id,w.head,volume,chapter,w.pages.join(","),params.imported??""].join("/")} item={item.id} head={w.head} volume={volume} chapter={chapter} kind={w.kind} lastPage={Math.max(0,...w.pages)} totalSaved={total}/>}
 <div className="draft-studio">
  <aside className="draft-navigator" aria-label="Manuscript structure">
   <div className="draft-nav-head"><BookOpen size={20} aria-hidden="true"/><div><strong>Manuscript</strong><small>{total} saved {total===1?"page":"pages"}</small></div></div>
   {volumes.map(v=><div key={v} className="draft-volume"><h3>Volume {v}</h3>{outline.filter(x=>x.volume===v).map(x=><Link key={x.chapter} href={url(v,x.chapter,1)} className="draft-chapter" aria-current={v===volume&&x.chapter===chapter?"location":undefined}><FileText size={17} aria-hidden="true"/><span>Chapter {x.chapter}<small>{x.saved===0?"Not started":x.saved+" saved"+(x.saved!==x.last_page?" · gaps":"")}</small></span>{v===volume&&x.chapter===chapter&&<ChevronRight size={16} aria-hidden="true"/>}</Link>)}{edit&&v===volume&&nextChapter&&<Link className="draft-add" href={url(v,nextChapter,1)}><Plus size={15} aria-hidden="true"/> New chapter</Link>}</div>)}
   {edit&&nextVolume&&<Link className="draft-add" href={url(nextVolume,1,1)}><Plus size={16} aria-hidden="true"/> New volume</Link>}
   <details className="draft-jump"><summary>Jump to a page</summary><Form action="/portal/supply" scroll={false} className="draft-location" key={volume+"/"+chapter+"/"+page}><input type="hidden" name="item" value={item.id}/><input type="hidden" name="section" value="content"/><label>Volume<input name="volume" type="number" min="1" max="10000" defaultValue={volume} required/></label><label>Chapter<input name="chapter" type="number" min="1" max="100" defaultValue={chapter} required/></label><label>Page<input name="pageNo" type="number" min="1" max="1000" defaultValue={page} required/></label><button type="submit" className="draft-secondary">Go to page</button></Form></details>
  </aside>
  <div className="draft-canvas">
   <div className="draft-canvas-head"><div><p className="draft-breadcrumb">Volume {volume} <ChevronRight size={13} aria-hidden="true"/> Chapter {chapter}</p><h3>Page {page}</h3></div><span className="draft-page-state">{w.selected?<><CheckCircle2 size={16} aria-hidden="true"/> Saved</>:"Not saved yet"}</span></div>
   <nav className="draft-pages" aria-label="Chapter pages">{[...new Set([...w.pages,page])].sort((a,b)=>a-b).map(n=><Link key={n} href={url(volume,chapter,n)} aria-label={"Page "+n+(w.pages.includes(n)?" saved":" unsaved")} aria-current={n===page?"page":undefined}>{n}{w.pages.includes(n)&&<CheckCircle2 size={12} aria-hidden="true"/>}</Link>)}{edit&&w.selected&&nextPage&&<Link className="draft-page-add" href={url(volume,chapter,nextPage)}><Plus size={16} aria-hidden="true"/> New page</Link>}</nav>
   {edit?<DraftPageEditor key={[volume,chapter,page,w.selected?.checksum??"",params.draft??""].join("/")} item={item.id} head={w.head} volume={volume} chapter={chapter} page={page} expected={w.selected?.checksum??""} kind={w.kind} savedBody={w.selected?.body??""} savedImage={savedImage} nextUrl={nextPage?url(volume,chapter,nextPage):null}/>:savedImage?<img className="draft-image" src={savedImage} alt={"Saved page "+page}/>:w.selected?.body?<div className="draft-reading">{w.selected.body}</div>:<div className="draft-empty"><FileText size={32} aria-hidden="true"/><p>No saved content on this page.</p></div>}
   {edit&&w.selected&&<details className="draft-remove"><summary>Page options</summary><form action={saveAuthorPage}><input type="hidden" name="item" value={item.id}/><input type="hidden" name="head" value={w.head}/><input type="hidden" name="volume" value={volume}/><input type="hidden" name="chapter" value={chapter}/><input type="hidden" name="pageNo" value={page}/><input type="hidden" name="expected" value={w.selected.checksum}/><input type="hidden" name="op" value="remove"/><label className="sp-check"><input type="checkbox" name="confirmRemove" required/>Confirm removal of this private page</label><button type="submit">Remove page</button></form></details>}
  </div>
 </div>
 <footer className="draft-next"><div><strong>{total>0?total+" page"+(total===1?"":"s")+" saved":"No pages saved yet"}</strong><p>{edit?"You can prepare content now or return later. Nothing is published yet.":"Rights review and official delivery are separate."}</p></div><Link className="draft-secondary" href={"/portal/supply?item="+item.id+(item.state==="draft"?"&section=rights":"&section=delivery")}>{item.state==="draft"?(total===0?"Skip to publishing rights":"Continue to publishing rights"):"Delivery & release"} <ArrowRight size={17} aria-hidden="true"/></Link></footer>
 </>}
 </section>;
}
