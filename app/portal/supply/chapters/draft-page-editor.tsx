"use client";
import {useState,useEffect,useRef,useId} from "react";
import {ImagePlus,Image as ImageIcon,FileText,ArrowRight,CheckCircle2} from "lucide-react";
import Link from "@/app/components/workspace-link";
import SubmitButton from "@/app/components/feedback/submit-button";
import {saveAuthorPage} from "./actions";
type Props={item:string;head:number;volume:number;chapter:number;page:number;expected:string;kind:"MANGA"|"LIGHT_NOVEL";savedBody:string;savedImage:string|null;nextUrl:string|null};
export default function DraftPageEditor(p:Props){
 const id=useId(),input=useRef<HTMLInputElement>(null);
 const [file,setFile]=useState<File|null>(null),[preview,setPreview]=useState<string|null>(null),[error,setError]=useState(""),[body,setBody]=useState(p.savedBody);
 const [replacing,setReplacing]=useState(false);
 const isImage=p.kind==="MANGA";
 const changed=isImage?!!file:body.trim()!==p.savedBody.trim();
 const valid=isImage?!!file&&!error:!!body.trim()&&body.length<=50000&&changed;
 useEffect(()=>{if(!file){setPreview(null);return;}const u=URL.createObjectURL(file);setPreview(u);return()=>URL.revokeObjectURL(u);},[file]);
 useEffect(()=>{if(!changed)return;const warn=(e:BeforeUnloadEvent)=>{e.preventDefault();e.returnValue="";};window.addEventListener("beforeunload",warn);return()=>window.removeEventListener("beforeunload",warn);},[changed]);
 return <form action={saveAuthorPage} className="draft-editor-form">
  <input type="hidden" name="item" value={p.item}/><input type="hidden" name="head" value={p.head}/><input type="hidden" name="volume" value={p.volume}/><input type="hidden" name="chapter" value={p.chapter}/><input type="hidden" name="pageNo" value={p.page}/><input type="hidden" name="expected" value={p.expected}/>
  {isImage?<><input className="draft-file-input" id={id} ref={input} name="image" type="file" accept="image/png,image/jpeg,image/webp" onChange={e=>{const next=e.target.files?.[0]??null;if(next&&(!["image/png","image/jpeg","image/webp"].includes(next.type)||next.size===0||next.size>768*1024)){setFile(null);setError("Choose a PNG, JPEG or WebP image up to 768 KiB.");e.target.value="";return;}setFile(next);setError("");}}/>
    {preview||p.savedImage&&!replacing?<div className="draft-preview"><img className="draft-image" src={preview??p.savedImage??""} alt={file?"Selected page preview":"Saved manuscript page"}/>{file?<p className="draft-filename">{file.name}</p>:null}<label className="draft-secondary draft-picker-small" htmlFor={id}><ImageIcon size={17} aria-hidden="true"/> {file?"Choose another image":"Replace image"}</label></div>:<label className="draft-upload" htmlFor={id}><ImagePlus size={44} strokeWidth={1.5} aria-hidden="true"/><strong>{p.savedImage?"Choose replacement image":"Add your page image"}</strong><span>PNG, JPEG or WebP · up to 768 KiB</span><span className="draft-upload-action">Choose image</span></label>}
    {error&&<p className="draft-inline-error" role="alert">{error}</p>}
   </>:<div className="draft-writing"><label htmlFor={id}><FileText size={18} aria-hidden="true"/> Page text</label><textarea id={id} name="body" rows={13} maxLength={50000} value={body} onChange={e=>setBody(e.target.value)} placeholder="Start writing your page here…" required/><small>{body.length.toLocaleString()} / 50,000 characters</small></div>}
  {changed&&<p className="draft-unsaved" role="status">Unsaved changes</p>}
  <div className="draft-editor-actions">
   {valid?<SubmitButton className="draft-primary" pendingLabel="Saving page…">Save {p.expected?"changes":"page"}</SubmitButton>:p.expected&&p.nextUrl?<Link className="draft-primary" href={p.nextUrl}>Next page <ArrowRight size={18} aria-hidden="true"/></Link>:!isImage&&!p.expected?<SubmitButton className="draft-primary" pendingLabel="Saving page…" disabled>Save page</SubmitButton>:null}
   {p.expected&&!changed&&<span className="draft-saved"><CheckCircle2 size={17} aria-hidden="true"/> Saved privately</span>}
   {changed&&<button className="draft-secondary" type="button" onClick={()=>{setFile(null);setError("");setReplacing(false);setBody(p.savedBody);if(input.current)input.current.value="";}}>Discard changes</button>}
  </div>
 </form>;
}
