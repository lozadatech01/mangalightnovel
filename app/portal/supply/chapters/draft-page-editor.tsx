"use client";
import {useState,useEffect,useRef,useId} from "react";
import {ImagePlus,Image as ImageIcon,FileText,ArrowRight,CheckCircle2,BookOpen,PenLine,FileUp,AlertCircle} from "lucide-react";
import Link from "@/app/components/workspace-link";
import SubmitButton from "@/app/components/feedback/submit-button";
import {saveAuthorPage} from "./actions";
type Props={item:string;head:number;volume:number;chapter:number;page:number;expected:string;kind:"MANGA"|"LIGHT_NOVEL";savedBody:string;savedImage:string|null;nextUrl:string|null};
const limit=768*1024;
// The backend accepts a single bounded PNG/JPEG/WebP page. Optimize oversized images locally, then let the author review the result.
async function prepareImage(file:File):Promise<{file:File;optimized:boolean}>{
 if(!/\.(png|jpe?g|webp)$/i.test(file.name)&&!["image/png","image/jpeg","image/webp"].includes(file.type))throw Error("Choose a PNG, JPEG or WebP image.");
 if(!file.size||file.size>15*1024*1024)throw Error("Choose an image smaller than 15 MB.");
 const image=await createImageBitmap(file);
 try{
  if(file.size<=limit&&image.width*image.height<=16000000)return {file,optimized:false};
  let scale=Math.min(1,2400/Math.max(image.width,image.height),Math.sqrt(16000000/(image.width*image.height)));
  const canvas=document.createElement("canvas");const ctx=canvas.getContext("2d");if(!ctx)throw Error("Image preparation is unavailable.");
  for(let i=0;i<6;i++){
   canvas.width=Math.max(1,Math.floor(image.width*scale));canvas.height=Math.max(1,Math.floor(image.height*scale));
   ctx.fillStyle="#fff";ctx.fillRect(0,0,canvas.width,canvas.height);ctx.drawImage(image,0,0,canvas.width,canvas.height);
   for(const quality of [.9,.82,.74]){
    const blob=await new Promise<Blob|null>(resolve=>canvas.toBlob(resolve,"image/webp",quality));
    if(blob&&blob.type==="image/webp"&&blob.size<=limit)return {file:new File([blob],file.name.replace(/\.[^.]+$/,"")+".webp",{type:"image/webp"}),optimized:true};
   }
   scale*=.8;
  }
  throw Error("This image could not be prepared within the upload limit. Try a smaller image.");
 }finally{image.close();}
}
export default function DraftPageEditor(p:Props){
 const id=useId(),input=useRef<HTMLInputElement>(null),textInput=useRef<HTMLInputElement>(null),request=useRef(0);
 const [file,setFile]=useState<File|null>(null),[preview,setPreview]=useState<string|null>(null),[error,setError]=useState(""),[body,setBody]=useState(p.savedBody);
 const [optimized,setOptimized]=useState(false),[busy,setBusy]=useState(false),[method,setMethod]=useState<"write"|"import"|null>(p.savedBody?"write":null);
 const isImage=p.kind==="MANGA";
 const changed=isImage?!!file:body.trim()!==p.savedBody.trim();
 const valid=!busy&&(isImage?!!file&&!error:!!body.trim()&&body.length<=50000&&changed);
 useEffect(()=>{if(!file){setPreview(null);return;}const u=URL.createObjectURL(file);setPreview(u);return()=>URL.revokeObjectURL(u);},[file]);
 useEffect(()=>{if(!changed)return;const warn=(e:BeforeUnloadEvent)=>{e.preventDefault();e.returnValue="";};window.addEventListener("beforeunload",warn);return()=>window.removeEventListener("beforeunload",warn);},[changed]);
 async function chooseImage(next:File|null){
  if(!next)return;const n=++request.current;setBusy(true);setError("");setFile(null);
  try{const out=await prepareImage(next);if(n===request.current){setFile(out.file);setOptimized(out.optimized);}}
  catch(e){if(n===request.current)setError(e instanceof Error&&e.message.startsWith("Choose")||e instanceof Error&&e.message.startsWith("This image")?e.message:"This image could not be opened. Choose a valid PNG, JPEG or WebP.");}
  finally{if(n===request.current){setBusy(false);if(input.current)input.current.value="";}}
 }
 async function chooseText(next:File|null){
  if(!next)return;const n=++request.current;setBusy(true);setError("");
  try{if(!next.name.toLowerCase().endsWith(".txt")||next.size>200000)throw Error("Select a UTF-8 TXT file of up to 200 KB.");const text=new TextDecoder("utf-8",{fatal:true}).decode(await next.arrayBuffer());if(!text.trim()||text.length>50000||text.includes("\u0000"))throw Error("Use a non-empty text file containing no more than 50,000 characters.");if(n===request.current){setBody(text);setMethod("write");}}
  catch(e){if(n===request.current)setError(e instanceof Error?e.message:"The text file could not be opened.");}
  finally{if(n===request.current){setBusy(false);if(textInput.current)textInput.current.value="";}}
 }
 return <form action={async f=>{if(isImage&&file)f.set("image",file);await saveAuthorPage(f);}} className="draft-editor-form">
  <input type="hidden" name="item" value={p.item}/><input type="hidden" name="head" value={p.head}/><input type="hidden" name="volume" value={p.volume}/><input type="hidden" name="chapter" value={p.chapter}/><input type="hidden" name="pageNo" value={p.page}/><input type="hidden" name="expected" value={p.expected}/>
  {isImage?<><input className="draft-file-input" id={id} ref={input} type="file" accept="image/png,image/jpeg,image/webp,.png,.jpg,.jpeg,.webp" onChange={e=>void chooseImage(e.target.files?.[0]??null)}/>
    {preview||p.savedImage?<div className="draft-preview"><img className="draft-image" src={preview??p.savedImage??""} alt={file?"Selected page preview":"Saved manuscript page"}/>{file&&<p className="draft-filename">{file.name} · {Math.ceil(file.size/1024)} KiB{optimized?" · Optimized for upload; inspect the preview before saving.":""}</p>}<label className="draft-secondary draft-picker-small" htmlFor={id}><ImageIcon size={17} aria-hidden="true"/> {file?"Choose another image":"Replace image"}</label></div>:<div className="draft-format-select"><h4>Add content</h4><p>Choose how to supply this manga page.</p><label className="draft-format-option available" htmlFor={id}><ImagePlus size={30} strokeWidth={1.6} aria-hidden="true"/><span><strong>Image file</strong><small>PNG, JPEG or WebP · Preview before saving</small></span><ArrowRight size={20} aria-hidden="true"/></label><div className="draft-format-option unavailable"><FileText size={25} aria-hidden="true"/><span><strong>PDF document</strong><small>Multi-page document import is not available yet.</small></span><span className="draft-format-status">Not available</span></div><details className="draft-format-help"><summary>Other source formats</summary><p>EPUB and PDF need document import support. For now, export manga pages as images before adding them. Images up to 15 MB may be optimized locally to the 768 KiB upload limit.</p></details></div>}
   </>:<><input className="draft-file-input" id={id+"-text"} ref={textInput} type="file" accept=".txt,text/plain" onChange={e=>void chooseText(e.target.files?.[0]??null)}/>
   {method===null?<div className="draft-format-select"><h4>Add content</h4><p>Choose how to supply this light-novel page.</p><button className="draft-format-option available" type="button" onClick={()=>setMethod("write")}><PenLine size={28} aria-hidden="true"/><span><strong>Write or paste text</strong><small>Use the built-in text editor.</small></span><ArrowRight size={20} aria-hidden="true"/></button><label className="draft-format-option available" htmlFor={id+"-text"}><FileUp size={28} aria-hidden="true"/><span><strong>Import a text file</strong><small>UTF-8 TXT · Review before saving</small></span><ArrowRight size={20} aria-hidden="true"/></label><div className="draft-format-option unavailable"><BookOpen size={25} aria-hidden="true"/><span><strong>PDF / EPUB</strong><small>Document and ebook import are not available yet.</small></span><span className="draft-format-status">Not available</span></div></div>:<div className="draft-writing"><div className="draft-writing-head"><label htmlFor={id}><FileText size={18} aria-hidden="true"/> Page text</label><label className="draft-secondary draft-picker-small" htmlFor={id+"-text"}>Import TXT</label></div><textarea id={id} name="body" rows={13} maxLength={50000} value={body} onChange={e=>setBody(e.target.value)} placeholder="Start writing your page here…" required/><small>{body.length.toLocaleString()} / 50,000 characters</small></div>}</>}
  {busy&&<p role="status" className="draft-unsaved">Preparing your file…</p>}
  {error&&<p className="draft-inline-error" role="alert"><AlertCircle size={16} aria-hidden="true"/> {error}</p>}
  {changed&&<p className="draft-unsaved" role="status">Unsaved changes</p>}
  <div className="draft-editor-actions">
   {valid?<SubmitButton className="draft-primary" pendingLabel="Saving page…">Save {p.expected?"changes":"page"}</SubmitButton>:p.expected&&p.nextUrl&&!changed&&!busy?<Link className="draft-primary" href={p.nextUrl}>Next page <ArrowRight size={18} aria-hidden="true"/></Link>:null}
   {p.expected&&!changed&&<span className="draft-saved"><CheckCircle2 size={17} aria-hidden="true"/> Saved privately</span>}
   {changed&&<button className="draft-secondary" type="button" onClick={()=>{request.current++;setFile(null);setError("");setBusy(false);setBody(p.savedBody);if(input.current)input.current.value="";}}>Discard changes</button>}
  </div>
 </form>;
}
