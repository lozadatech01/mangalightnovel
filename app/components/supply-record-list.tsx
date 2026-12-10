"use client";
import {displayRecordTitle} from "@/lib/books/bookstore";

import {useState} from "react";
import {Search,FileText,BookOpen,ArrowRight,Clock3,AlertCircle,Upload,CheckCircle2} from "lucide-react";
import Link from "@/app/components/workspace-link";
import {formatReceiptDate,type SupplyRead} from "@/lib/portal/supply-model";
import {presentTitle,matchesTitleFilter,type TitleLifecycle,type TitleFilter} from "@/lib/portal/title-lifecycle";
export default function SupplyRecordList({items,lifecycle=[],creator=true,paginated=false,initialStatus="all"}:{items:SupplyRead["items"];lifecycle?:TitleLifecycle[];creator?:boolean;paginated?:boolean;initialStatus?:TitleFilter}){
 const [query,setQuery]=useState(""),[filter,setFilter]=useState<TitleFilter>(initialStatus);
 const byId=new Map(lifecycle.map(x=>[x.id,x]));
 const records=items.slice(0,25).map(x=>{const row=byId.get(x.id);return {...x,p:presentTitle(x.state,row?.revision===x.revision?row:undefined,creator)}});
 const filters:{id:TitleFilter;label:string}[]=[{id:"all",label:"All titles"},{id:"draft",label:"Drafts"},{id:"progress",label:"In progress"},{id:"published",label:"Published"}];
 // The existing Overview count includes all submissions. Preserve that deep link without adding a permanent redundant tab.
 if(initialStatus==="submitted")filters.push({id:"submitted",label:"All submissions"});
 const shown=records.filter(x=>matchesTitleFilter(filter,x.state,x.p)&&x.title.toLowerCase().includes(query.trim().toLowerCase()));
 const uncertain=records.some(x=>byId.get(x.id)?.revision!==x.revision);
 const overlap=records.some(x=>x.p.published>0&&(x.state==="draft"||x.p.progress));
 const counts=(id:TitleFilter)=>records.filter(x=>matchesTitleFilter(id,x.state,x.p)).length;
 return <div className="ink-title-index">
 <div className="ink-index-toolbar"><div className="ink-index-tabs" role="group" aria-label="Title status on this page">{filters.map(({id,label})=><button key={id} type="button" aria-pressed={filter===id} onClick={()=>setFilter(id)}>{label} <span>{id==="published"&&uncertain?"—":counts(id)}</span></button>)}</div><label className="ink-index-search"><Search size={18} aria-hidden="true"/><span className="sr-only">Find title on this page</span><input type="search" maxLength={100} value={query} placeholder="Find a title…" onChange={e=>setQuery(e.target.value)}/></label></div>
 {uncertain&&<p className="ink-main-muted" role="status">Some publishing statuses could not be checked. Refresh for current availability.</p>}
 {(paginated||filter!=="all"||query.trim())&&<p className="ink-main-muted" role="status">{shown.length} of {records.length} titles on this page{filter==="published"?" · includes previously released editions":""}</p>}
 {overlap&&<p className="ink-main-muted">A title can have a published edition and a new draft or submission at the same time.</p>}
 {shown.length?<ul className="ink-title-list lifecycle-title-list">{shown.map(x=>{
 const p=x.p,Icon=x.state==="draft"?FileText:p.tone==="attention"?AlertCircle:p.label==="Content delivery authorized"?Upload:p.tone==="published"?CheckCircle2:p.tone==="ready"?BookOpen:Clock3;
 const href="/portal/supply?item="+x.id+(p.section?"&section="+p.section:"");
 return <li key={x.id}><span className="ink-title-icon" data-tone={p.tone}><Icon size={23} strokeWidth={1.7} aria-hidden="true"/></span><div className="ink-title-summary"><h3>{displayRecordTitle(x.title)}</h3><p className="ink-title-status" data-tone={p.tone}>{p.label}</p>{p.detail&&p.detail!=="Not submitted"&&<p className="ink-title-context">{p.detail}</p>}{p.published>0&&<p className="ink-title-editions">{p.published} published {p.published===1?"edition":"editions"} · release history</p>}<p className="ink-title-updated">Updated {formatReceiptDate(x.updated_at)} PHT</p></div><Link className={p.label==="Content delivery authorized"||p.tone==="attention"&&p.action==="Review feedback"?"ink-main-primary":"ink-main-secondary"} href={href}>{p.action}<ArrowRight size={16} aria-hidden="true"/></Link></li>;
 })}</ul>:<div className="ink-main-empty"><Search size={30} aria-hidden="true"/><h2>{query.trim()?"No matching titles":filter==="published"?(uncertain?"Published status unavailable":"No published titles on this page"):filter==="draft"?"No drafts on this page":filter==="progress"?"No titles in progress on this page":"No matching titles"}</h2><p>{filter==="published"&&!query.trim()?"Released editions will appear here once publication begins.":"Try another filter or search."}</p><button className="ink-main-secondary" type="button" onClick={()=>{setQuery("");setFilter("all");}}>Show all titles</button></div>}
 </div>;
}
