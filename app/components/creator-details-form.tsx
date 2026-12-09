"use client";
import {useActionState,useState} from "react";
import {ArrowRight,CheckCircle2,Image as ImageIcon,FileText,Undo2,Redo2} from "lucide-react";
import Link from "./workspace-link";
import {saveSupplyWork} from "@/app/actions/supply-work";
import {creatorDetailsComplete,languages} from "@/lib/portal/creator-intake";
import type {Values} from "@/lib/portal/supply-model";
type Details={title:string;content_kind:string;language:string};
export default function CreatorDetailsForm({item,invitation,revision,title,values,savedDraft}:{item:string;invitation:string|null;revision:number;title:string;values:Values;savedDraft:boolean}){
 const initial:Details={title,content_kind:String(values.content_kind??""),language:String(values.language??"")};
 const [timeline,setTimeline]=useState({entries:[initial],position:0});
 const [result,action,saving]=useActionState(saveSupplyWork,{error:""});
 const d=timeline.entries[timeline.position];
 const format=d.content_kind==="MANGA"?"pages":d.content_kind==="LIGHT_NOVEL"?"text":"";
 const complete=creatorDetailsComplete(d.title,{...d,format});
 const same=d.title.trim()===initial.title.trim()&&d.content_kind===initial.content_kind&&d.language===initial.language&&format===values.format;
 const continueOnly=savedDraft&&revision>0&&same&&complete;
 function change(key:keyof Details,value:string){setTimeline(s=>{const current=s.entries[s.position];if(current[key]===value)return s;const entries=[...s.entries.slice(0,s.position+1),{...current,[key]:value}].slice(-50);return {entries,position:entries.length-1};});}
 function step(delta:number){setTimeline(s=>({...s,position:Math.max(0,Math.min(s.entries.length-1,s.position+delta))}));}
 return <form className="ink-supplier-form ink-details-form" action={action}>
  <input type="hidden" name="item" value={item}/><input type="hidden" name="invitation" value={invitation??""}/><input type="hidden" name="expected" value={revision}/><input type="hidden" name="titleStep" value="details"/><input type="hidden" name="intent" value="draft"/><input type="hidden" name="format" value={format}/>
  <header className="ink-form-heading"><div><h2>Title information</h2><p>Enter the basic information about your work.</p></div><div className="ink-edit-tools" aria-label="Unsaved edit history"><button type="button" title="Undo unsaved edit" aria-label="Undo unsaved edit" disabled={saving||timeline.position===0} onClick={()=>step(-1)}><Undo2 size={18}/></button><button type="button" title="Redo unsaved edit" aria-label="Redo unsaved edit" disabled={saving||timeline.position>=timeline.entries.length-1} onClick={()=>step(1)}><Redo2 size={18}/></button></div></header>
  {result.error&&<p className="ink-form-error" role="alert">{result.error}</p>}
  <div className="ink-form-grid"><label className="ink-form-wide">Title<input name="title" type="text" value={d.title} onChange={e=>change("title",e.target.value)} minLength={2} maxLength={160} required placeholder="Enter your title"/></label>
  <label>Content type<select name="content_kind" value={d.content_kind} onChange={e=>change("content_kind",e.target.value)} required><option value="">Choose a type</option>{d.content_kind&&!["MANGA","LIGHT_NOVEL"].includes(d.content_kind)&&<option disabled value={d.content_kind}>Previous type: {d.content_kind}</option>}<option value="MANGA">Manga</option><option value="LIGHT_NOVEL">Light novel</option></select></label>
  <label>Language<select name="language" value={d.language} onChange={e=>change("language",e.target.value)} required><option value="">Choose a language</option>{d.language&&!Object.hasOwn(languages,d.language)&&<option disabled value={d.language}>Previous language: {d.language}</option>}{Object.entries(languages).map(([id,label])=><option key={id} value={id}>{label}</option>)}</select></label></div>
  <div className="ink-format-record"><span className="ink-format-icon">{format==="pages"?<ImageIcon size={24} aria-hidden="true"/>:<FileText size={24} aria-hidden="true"/>}</span><div><small>Content format · Automatic</small><strong>{format==="pages"?"Page images":format==="text"?"Text":"Choose a content type"}</strong><p>Determined by the type of work. Add your manuscript in Content.</p></div></div>
  {values.format==="epub"&&<p className="ink-form-warning">EPUB is not supported in the current reading pipeline. Saving uses the supported format; previous metadata versions remain available.</p>}
  {revision>0&&initial.content_kind&&d.content_kind!==initial.content_kind&&<p className="ink-form-warning">Changing content type changes which prepared pages are shown. Check your manuscript before continuing.</p>}
  <footer className="ink-form-footer"><div className="ink-form-completion" role="status">{complete?<><CheckCircle2 size={19} aria-hidden="true"/><span>{continueOnly?"All required details saved":"All required details completed"}</span></>:<span>Complete the title, content type and language.</span>}{!same&&revision>0&&<small>Unsaved changes</small>}</div>{continueOnly?<Link className="ink-form-primary" href={"/portal/supply?item="+item+"&section=content"}>Continue to content <ArrowRight size={18} aria-hidden="true"/></Link>:<button type="submit" className="ink-form-primary" disabled={saving||!complete}>{saving?"Saving…":"Save and continue"}<ArrowRight size={18} aria-hidden="true"/></button>}</footer>
 </form>;
}
