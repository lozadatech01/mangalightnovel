"use client";
import {useState} from "react";
import {Search,FileText,BookOpen,ArrowRight} from "lucide-react";
import Link from "@/app/components/workspace-link";
import {formatReceiptDate,type SupplyRead} from "@/lib/portal/supply-model";
export default function SupplyRecordList({items,initialStatus="all"}:{items:SupplyRead["items"];initialStatus?:"all"|"draft"|"submitted"}){
 const [query,setQuery]=useState(""),[filter,setFilter]=useState<string>(initialStatus);const records=items.slice(0,25);
 const shown=records.filter(x=>(filter==="all"||x.state===filter)&&x.title.toLowerCase().includes(query.trim().toLowerCase()));
 return <div className="ink-title-index"><div className="ink-index-toolbar"><div className="ink-index-tabs" role="group" aria-label="Title status on this page">{(["all","draft","submitted"] as const).map(status=><button key={status} type="button" aria-pressed={filter===status} onClick={()=>setFilter(status)}>{status==="all"?"All titles":status==="draft"?"Drafts":"Submitted"} <span>{status==="all"?records.length:records.filter(x=>x.state===status).length}</span></button>)}</div><label className="ink-index-search"><Search size={18} aria-hidden="true"/><span className="sr-only">Find title on this page</span><input type="search" maxLength={100} value={query} placeholder="Find a title…" onChange={e=>setQuery(e.target.value)}/></label></div>
 <p className="ink-main-muted" role="status">{shown.length} of {records.length} titles on this page</p>
 {shown.length?<ul className="ink-title-list">{shown.map(x=><li key={x.id}><span className="ink-title-icon">{x.state==="draft"?<FileText size={24} strokeWidth={1.6} aria-hidden="true"/>:<BookOpen size={24} strokeWidth={1.6} aria-hidden="true"/>}</span><div><h3>{x.title}</h3><p>{x.state==="draft"?"Private draft":"Submitted for review"} · Updated {formatReceiptDate(x.updated_at)} PHT</p></div><Link className={x.state==="draft"?"ink-main-primary":"ink-main-secondary"} href={"/portal/supply?item="+x.id}>{x.state==="draft"?"Continue draft":"View submission"}<ArrowRight size={16} aria-hidden="true"/></Link></li>)}</ul>:<div className="ink-main-empty"><Search size={30} aria-hidden="true"/><h2>No matching titles</h2><p>Try a different search or show all titles.</p><button className="ink-main-secondary" type="button" onClick={()=>{setQuery("");setFilter("all");}}>Clear filters</button></div>}</div>;
}
