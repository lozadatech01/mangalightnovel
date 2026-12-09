"use client";
import {useEffect,useId,useRef,useState} from "react";
import {FileUp,FileText,Images,BookOpen,ChevronLeft,ChevronRight,CheckCircle2,AlertCircle,X} from "lucide-react";
import Link from "@/app/components/workspace-link";
import {appendImportedPage} from "./actions";
import {importFiles,type ImportedPage,type ImportKind} from "./import-files";
type Props={item:string;head:number;volume:number;chapter:number;kind:"MANGA"|"LIGHT_NOVEL";lastPage:number;totalSaved:number};
export default function ManuscriptImporter(p:Props){
 const id=useId(),picker=useRef<HTMLInputElement>(null),stop=useRef(false),running=useRef(false);
 const [open,setOpen]=useState(false),[source,setSource]=useState<ImportKind|null>(null),[pages,setPages]=useState<ImportedPage[]>([]),[note,setNote]=useState(""),[error,setError]=useState(""),[busy,setBusy]=useState(false),[saving,setSaving]=useState(false),[progress,setProgress]=useState(""),[done,setDone]=useState(0),[index,setIndex]=useState(0),[complete,setComplete]=useState(false),[interrupted,setInterrupted]=useState(false),[preview,setPreview]=useState<string|null>(null);
 const [start,setStart]=useState(p.lastPage+1);
 const selected=pages[index];
 const options:{id:ImportKind;name:string;desc:string;accept:string;icon:typeof FileText}[]=p.kind==="MANGA"?[{id:"pdf",name:"PDF document",desc:"Convert each page to a manga image",accept:".pdf,application/pdf",icon:FileText},{id:"images",name:"Multiple images",desc:"PNG, JPEG or WebP in filename order",accept:".png,.jpg,.jpeg,.webp,image/png,image/jpeg,image/webp",icon:Images},{id:"cbz",name:"Comic archive",desc:"CBZ or ZIP containing page images",accept:".cbz,.zip",icon:BookOpen}]:[{id:"epub",name:"EPUB ebook",desc:"Extract text in the ebook's reading order",accept:".epub,application/epub+zip",icon:BookOpen},{id:"pdf",name:"PDF document",desc:"Extract selectable text from each page",accept:".pdf,application/pdf",icon:FileText},{id:"txt",name:"Text document",desc:"UTF-8 TXT, split into readable pages",accept:".txt,text/plain",icon:FileText}];
 const option=options.find(x=>x.id===source);
 useEffect(()=>{if(!selected?.image){setPreview(null);return;}const url=URL.createObjectURL(selected.image);setPreview(url);return()=>URL.revokeObjectURL(url);},[selected]);
 useEffect(()=>()=>{stop.current=true;},[]);
 useEffect(()=>{if(complete||interrupted||!busy&&!saving&&!pages.length)return;const warn=(e:BeforeUnloadEvent)=>{e.preventDefault();e.returnValue="";};window.addEventListener("beforeunload",warn);return()=>window.removeEventListener("beforeunload",warn);},[busy,saving,pages.length,complete,interrupted]);
 async function choose(files:File[]){
  if(!source||!files.length||running.current)return;running.current=true;setBusy(true);setError("");setPages([]);setDone(0);setComplete(false);setInterrupted(false);setIndex(0);setNote("");stop.current=false;
  try{const result=await importFiles(p.kind,source,files,(n,total)=>setProgress("Preparing "+n+" of "+total));if(start+result.pages.length-1>1000||p.totalSaved+result.pages.length>10000)throw Error("Not enough available page positions in this chapter or title. Choose a different chapter or smaller file.");setPages(result.pages);setNote(result.note);}
  catch(e){setError(e instanceof Error?e.message:"Unable to prepare the file.");}
  finally{setBusy(false);running.current=false;setProgress("");if(picker.current)picker.current.value="";}
 }
 async function save(){
  if(running.current||!pages.length||complete||interrupted)return;running.current=true;stop.current=false;setSaving(true);setError("");
  let count=0;
  const errors:Record<string,string>={occupied:"A destination page is already saved. No existing page was overwritten.",locked:"This draft changed or was submitted.",invalid:"A page failed validation.",storage:"Image storage failed.",limit:"The draft page limit was reached.",uncertain:"The last save could not be confirmed. Reopen the chapter before retrying.",unavailable:"The workspace is unavailable."};
  try{for(let i=0;i<pages.length;i++){if(stop.current)break;const page=pages[i],data=new FormData();for(const [k,v] of Object.entries({item:p.item,head:p.head,volume:p.volume,chapter:p.chapter,pageNo:start+i}))data.set(k,String(v));if(page.image)data.set("image",page.image);else data.set("body",page.body??"");setProgress("Saving "+(i+1)+" of "+pages.length);const result=await appendImportedPage(data);if(result.status!=="saved")throw Error(errors[result.status]??"Import stopped.");count=i+1;setDone(count);}
   if(count===pages.length)setComplete(true);else{setInterrupted(true);setError("Import stopped. Saved pages remain in your chapter.");}
  }catch(e){setInterrupted(true);setError(e instanceof Error?e.message:"Import stopped. Check the saved pages before retrying.");}
  finally{running.current=false;setSaving(false);setProgress("");}
 }
 const reload="/portal/supply?"+new URLSearchParams({item:p.item,section:"content",volume:String(p.volume),chapter:String(p.chapter),pageNo:String(done?start:Math.max(1,p.lastPage)),imported:String(done)});
 return <section className="draft-import" aria-label="Import manuscript">
 {!open?<button type="button" className="draft-secondary" onClick={()=>{setStart(p.lastPage+1);setOpen(true);}}><FileUp size={18} aria-hidden="true"/> Import manuscript</button>:<div className="draft-import-panel">
 <header><div><h4>Import manuscript</h4><p>Volume {p.volume} · Chapter {p.chapter} · Append from page {start}</p></div>{!busy&&!saving&&!complete&&!interrupted&&<button className="draft-secondary" type="button" aria-label="Cancel manuscript import" onClick={()=>{setOpen(false);setPages([]);setSource(null);setError("");}}><X size={17} aria-hidden="true"/></button>}</header>
 {start>1000?<p>This chapter has no available page positions. Choose a new chapter.</p>:complete||interrupted?<div className="draft-import-result" role="status"><CheckCircle2 size={22} aria-hidden="true"/><strong>{done} of {pages.length} pages saved privately</strong>{error&&<p role="alert">{error}</p>}<Link href={reload} className="draft-primary">Open saved chapter <ChevronRight size={18} aria-hidden="true"/></Link><p>Reopen the chapter before importing more. Existing pages are never overwritten.</p></div>:<>
 {!pages.length&&!busy&&<><p>Choose a source. The original file is processed in your browser; only prepared pages are saved.</p><div className="draft-import-options">{options.map(x=><button key={x.id} type="button" className="draft-format-option available" aria-pressed={source===x.id} onClick={()=>{setSource(x.id);setError("");}}><x.icon size={27} aria-hidden="true"/><span><strong>{x.name}</strong><small>{x.desc}</small></span>{source===x.id?<CheckCircle2 size={19} aria-hidden="true"/>:<ChevronRight size={19} aria-hidden="true"/>}</button>)}</div>{option&&<><input id={id} ref={picker} className="draft-file-input" type="file" accept={option.accept} multiple={source==="images"} onChange={e=>void choose(Array.from(e.target.files??[]))}/><label htmlFor={id} className="draft-primary">Choose {option.name.toLowerCase()}</label></>}<p className="draft-import-limit">Up to 40 MB total and 100 prepared pages per import. Password-protected documents, scanned text PDFs and unsupported formats cannot be converted to text.</p></>}
 {busy&&<p role="status">{progress||"Opening file…"}</p>}
 {error&&<p className="draft-inline-error" role="alert"><AlertCircle size={17} aria-hidden="true"/>{error}</p>}
 {!!pages.length&&<><div className="draft-import-review"><strong>{pages.length} pages ready to append</strong><p>{note}</p><p>Destination: pages {start}–{start+pages.length-1}. Existing pages will not be replaced.</p></div><div className="draft-import-preview"><div className="draft-import-nav"><button className="draft-secondary" type="button" disabled={index===0||saving} onClick={()=>setIndex(i=>i-1)} aria-label="Previous preview"><ChevronLeft size={18}/></button><span>{index+1} / {pages.length} · {selected?.label}</span><button className="draft-secondary" type="button" disabled={index===pages.length-1||saving} onClick={()=>setIndex(i=>i+1)} aria-label="Next preview"><ChevronRight size={18}/></button></div>{preview?<img className="draft-image" src={preview} alt={"Prepared "+selected.label}/>:selected?.body?<div className="draft-reading">{selected.body}</div>:null}</div>{saving?<><progress max={pages.length} value={done}/><p role="status">{progress}</p><button type="button" className="draft-secondary" onClick={()=>{stop.current=true;}}>Stop after current page</button></>:<button type="button" className="draft-primary" onClick={()=>void save()}>Save {pages.length} private pages</button>}</>}
 </>}
 </div>}
 </section>;
}
