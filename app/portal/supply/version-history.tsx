"use client";
import {useState,useRef} from "react";
import {History,ChevronDown,CheckCircle2,Clock3,LoaderCircle,LockKeyhole} from "lucide-react";
import Link from "@/app/components/workspace-link";
import {compareTitleVersion,type VersionComparison} from "./version-history-actions";
import "./version-history.css";
type Version={revision:number;state:"draft"|"submitted";date:string;label:string;recorded:string};
export default function VersionHistory({item,head,viewed,versions}:{item:string;head:number;viewed:number;versions:Version[]}){
 const [expanded,setExpanded]=useState<number|null>(null);
 const [loaded,setLoaded]=useState<Record<number,VersionComparison>>({});
 const [pending,setPending]=useState<Record<number,boolean>>({});
 const inFlight=useRef(new Set<number>());
 const rows=[...versions].sort((a,b)=>b.revision-a.revision);
 async function load(revision:number){
  if(inFlight.current.has(revision))return;
  inFlight.current.add(revision);setPending(s=>({...s,[revision]:true}));
  try{const result=await compareTitleVersion(item,revision,head);setLoaded(s=>({...s,[revision]:result}));}
  catch{setLoaded(s=>({...s,[revision]:{status:"unavailable"}}));}
  finally{inFlight.current.delete(revision);setPending(s=>({...s,[revision]:false}));}
 }
 function toggle(revision:number){
  if(expanded===revision){setExpanded(null);return;}
  setExpanded(revision);
  if(!loaded[revision])void load(revision);
 }
 return <details className="title-history">
  <summary className="title-history-toggle"><History size={19} aria-hidden="true"/><span>Version history</span><small>{rows.length} saved {rows.length===1?"version":"versions"}</small><ChevronDown className="history-chevron" size={19} aria-hidden="true"/></summary>
  <div className="title-history-body">
   <p>Compare saved title details and publishing rights with the latest version. Manuscript pages, approvals and payments have separate records; this is not a content backup.</p>
   {viewed!==head&&<p>You are viewing version {viewed}. Comparisons use the latest saved version ({head}). <Link href={"/portal/supply?item="+item}>Return to latest version</Link>.</p>}
   {!rows.length?<p>No saved versions available.</p>:<ol className="history-timeline">{rows.map(v=>{
    const current=v.revision===head,open=expanded===v.revision,result=loaded[v.revision],loading=pending[v.revision];
    const id="history-"+item+"-"+v.revision;
    return <li key={v.revision} className="history-row"><div className={"history-mark"+(current?" current":"")}>{current?<CheckCircle2 size={20} aria-hidden="true"/>:<Clock3 size={18} aria-hidden="true"/>}</div><div className="history-entry">
      {current?<div className="history-current"><div><strong>Version {v.revision} <span>· Current saved version</span></strong><small>{v.label} · {v.recorded}</small></div><span className="history-current-label">Latest</span></div>:<button type="button" className="history-revision" aria-expanded={open} aria-controls={id} onClick={()=>toggle(v.revision)}><span><strong>Version {v.revision}</strong><small>{v.label} · {v.recorded}</small></span><span className="history-compare-label">{result?.status==="ok"?result.changes.length===0?"No changes":result.changes.length+" changed "+(result.changes.length===1?"field":"fields"):"Compare"}<ChevronDown size={18} aria-hidden="true"/></span></button>}
      {!current&&<div id={id} hidden={!open} className="history-panel">
       {open&&(loading?<p className="history-loading" role="status"><LoaderCircle size={18} className="history-spinner" aria-hidden="true"/> Loading saved version…</p>:result?.status==="changed"?<p role="alert">A newer version has been saved. <Link href={"/portal/supply?item="+item}>Open latest version</Link> to compare accurately.</p>:result?.status!=="ok"?<div className="history-failure"><p role="alert">This version could not be loaded.</p><button type="button" className="history-retry" onClick={()=>void load(v.revision)}>Try again</button></div>:<>
       <p className="history-comparison-title">Version {v.revision} → Version {head}</p>
       {result.changes.length?<dl className="history-diffs">{result.changes.map(c=><div key={c.key}><dt>{c.label}</dt><dd><div className="history-previous"><span>Previous · v{v.revision}</span><p>{c.before}</p></div><div className="history-latest"><span>Current · v{head}</span><p>{c.after}</p></div></dd></div>)}</dl>:<p>No changes to saved title details or submission status compared with the latest version.</p>}
       <details className="history-full"><summary><LockKeyhole size={14} aria-hidden="true"/> View full version {v.revision} <span>Read only</span><ChevronDown size={16} aria-hidden="true"/></summary><dl>{result.facts.map(f=><div key={f.key}><dt>{f.label}</dt><dd>{f.value}</dd></div>)}</dl></details>
       </>)}
      </div>}
    </div></li>;
   })}</ol>}
  </div>
 </details>;
}
