import {createClient} from "@/lib/supabase/server";
import Link from "./workspace-link";
import Form from "next/form";
import {BookOpen,ArrowLeft,ArrowRight} from "lucide-react";
import "./school-samples.css";
type Sample={id:string;title:string;summary:string;slug:string;kind:string;content:unknown};
type Chapter={title:string;text:string};
function chapters(s:Sample):Chapter[]{
 const c=s.content as {chapters?:Chapter[]}|null;
 return s.kind==="text"&&Array.isArray(c?.chapters)?c.chapters.filter(x=>typeof x.title==="string"&&typeof x.text==="string"):[];
}
function href(q:string,id?:string,chapter?:number){
 const p=new URLSearchParams({view:"samples"});if(q)p.set("q",q);if(id)p.set("sample",id);if(chapter!==undefined)p.set("chapter",String(chapter));return "/portal?"+p.toString();
}
export default async function SchoolSamples({search,sampleId,chapter}:{search:string;sampleId?:string;chapter?:string}){
 const db=await createClient();
 const {data,error}=await db.rpc("school_customer_samples",{p_query:search});
 const rows=!error&&Array.isArray(data)?data as Sample[]:null;
 const selected=rows?.find(s=>s.id===sampleId);
 const entries=selected?chapters(selected):[];
 const index=typeof chapter==="string"&&/^[0-9]{1,3}$/.test(chapter)?Number(chapter):null;
 const active=index!==null?entries[index]:undefined;
 return <section className="sample-workspace" aria-label="Classroom sample reading">
 <header className="store-heading"><p className="store-meta">Classroom demonstration · Free preview</p><h1>{selected?selected.title.replace(/^\[QA\]\s*/,""):"Sample reading"}</h1><p className="store-muted">Original classroom fiction. Not a commercial release.</p></header>
 {rows===null?<div className="ink-main-empty"><h2>Samples unavailable</h2><Link className="store-primary" href={href(search)}>Try again</Link></div>:sampleId&&!selected?<div className="ink-main-empty"><h2>Sample unavailable</h2><Link className="store-primary" href={href(search)}>View samples</Link></div>:selected?<><Link className="store-back" href={index!==null?href(search,selected.id):href(search)}><ArrowLeft size={17} aria-hidden="true"/>{index!==null?"Back to chapters":"All samples"}</Link>
 {index!==null?<>{active?<article className="sample-reading"><h2>{active.title}</h2>{active.text.split(/\n\n+/).map((p,j)=><p key={j}>{p}</p>)}<nav aria-label="Sample chapter navigation">{index>0&&<Link className="store-wishlist-link" href={href(search,selected.id,index-1)}>Previous chapter</Link>}{index+1<entries.length&&<Link className="store-primary" href={href(search,selected.id,index+1)}>Next chapter <ArrowRight size={16}/></Link>}</nav></article>:<p>Chapter unavailable.</p>}</>:<><p className="store-muted">{selected.summary}</p><div className="sample-chapter-list">{entries.length?entries.map((c,i)=><Link className="store-edition" key={i} href={href(search,selected.id,i)}><BookOpen size={22}/><span>{c.title}</span><ArrowRight size={17}/></Link>):<p>Preview unavailable.</p>}</div></>}
 </>:<><Form action="/portal" className="store-search-line"><input type="hidden" name="view" value="samples"/><label className="store-search-field"><span className="sr-only">Search sample titles</span><input type="search" name="q" defaultValue={search} placeholder="Search samples" maxLength={100}/></label><button className="store-primary" type="submit">Search</button></Form>
 {rows.length?<div className="sample-grid">{rows.map(s=><Link key={s.id} className="sample-card" href={href(search,s.id)}><BookOpen size={24} aria-hidden="true"/><div><h2>{s.title.replace(/^\[QA\]\s*/,"")}</h2><p>{s.summary}</p><span>View chapters <ArrowRight size={16}/></span></div></Link>)}</div>:<div className="ink-main-empty"><h2>No matching samples</h2><Link className="store-primary" href={href("")}>Clear search</Link></div>}</>}
 </section>;
}
