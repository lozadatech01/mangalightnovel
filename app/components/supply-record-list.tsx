"use client";
import {useState} from "react";
import "./supplier-workdesk.css";
import Link from "next/link";
import {formatReceiptDate,supplyLabel,type SupplyRead} from "@/lib/portal/supply-model";
export default function SupplyRecordList({items,initialStatus="all"}:{items:SupplyRead["items"];initialStatus?:"all"|"draft"|"submitted"}){
 const [query,setQuery]=useState("");const [filter,setFilter]=useState<string>(initialStatus);const records=items.slice(0,25);
 const shown=records.filter(x=>(filter==="all"||x.state===filter)&&x.title.toLowerCase().includes(query.trim().toLowerCase()));
 return <><div className="sp-form"><label>Find work on this page<input type="search" maxLength={100} value={query} onChange={e=>setQuery(e.target.value)}/></label></div><div className="supplier-title-filters" role="group" aria-label="Title status on this page">{(["all","draft","submitted"] as const).map(status=><button key={status} type="button" aria-pressed={filter===status} onClick={()=>setFilter(status)}>{status==="all"?"All titles":status==="draft"?"Drafts":"Submitted"} ({status==="all"?records.length:records.filter(x=>x.state===status).length})</button>)}</div><p role="status">{shown.length} of {records.length} records on this page</p>{shown.length?<ul className="sr-list">{shown.map(x=><li key={x.id} className="sr-list-item"><div><strong>{x.title}</strong><small>{supplyLabel(x.state)} · Version {x.revision} · {formatReceiptDate(x.updated_at)} PHT</small></div><Link className="sr-link" href={"/portal/supply?item="+x.id}>{x.state==="draft"?"Continue draft":"Review submission"}</Link></li>)}</ul>:<p>No matching records. <button type="button" onClick={()=>{setQuery("");setFilter("all");}}>Clear filters</button></p>}</>;
}
