"use client";
import {useEffect,useRef,useState} from "react";
import {acknowledge,deliver} from "./actions";
export type Checkpoint={attempt:string;page:number;total:number;completed:boolean};
export default function Reader({listing,checkpoint,autoOpen=false}:{listing:string;checkpoint:Checkpoint|null;autoOpen?:boolean}){
 const attempt=useRef("");const pending=useRef(false);
 const [page,setPage]=useState(0),[content,setContent]=useState<Awaited<ReturnType<typeof deliver>>>(null),[busy,setBusy]=useState(false),[done,setDone]=useState(false),[error,setError]=useState(""),[font,setFont]=useState(18);
 async function open(target:number,start?:string){
 if(pending.current)return;pending.current=true;setBusy(true);setError("");
 try{if(start)attempt.current=start;attempt.current||=crypto.randomUUID();const result=await deliver(listing,attempt.current,target);if(!result)throw Error();if(result.image){const img=new Image();img.src=result.image;await img.decode();}
 if(!await acknowledge(listing,attempt.current,target,result.release,result.token,result.issued,false))throw Error();
 setContent(result);setPage(target);setDone(false);window.scrollTo(0,0);
 }catch{setError("This page could not be opened. Retry, or start the chapter again if the saved version changed.");}finally{pending.current=false;setBusy(false);}
 }
 async function finish(){if(!content||pending.current)return;pending.current=true;setBusy(true);setError("");try{if(!await acknowledge(listing,attempt.current,page,content.release,content.token,content.issued,true))throw Error();setDone(true);}catch{setError("Completion could not be saved. Try again.");}finally{pending.current=false;setBusy(false);}}
 const restart=()=>open(1,crypto.randomUUID());
 const autoOpened=useRef(false);
 useEffect(()=>{if(autoOpen&&!autoOpened.current){autoOpened.current=true;if(checkpoint&&!checkpoint.completed)void open(checkpoint.page,checkpoint.attempt);else void restart();}},[autoOpen]);
 return <section>{!content?<><p>{busy?"Opening chapter…":checkpoint?(checkpoint.completed?"You completed this chapter. Read it again anytime.":"Saved reading position: page "+checkpoint.page+" of "+checkpoint.total):"Start this chapter."}</p>{checkpoint&&!checkpoint.completed&&<button type="button" disabled={busy} onClick={()=>open(checkpoint.page,checkpoint.attempt)}>Continue from page {checkpoint.page}</button>}<button type="button" disabled={busy} onClick={restart}>{checkpoint?"Start from beginning":"Start reading"}</button></>:<><p role="status">{done?"Chapter completed · ":""}Page {page} of {content.total}</p><progress aria-label="Reading position" value={page} max={content.total}/>{content.body&&<><div className="sr-actions"><button type="button" disabled={font<=14} onClick={()=>setFont(n=>n-2)} aria-label="Smaller text">A−</button><button type="button" disabled={font>=28} onClick={()=>setFont(n=>n+2)} aria-label="Larger text">A+</button></div><article style={{whiteSpace:"pre-wrap",fontSize:font,lineHeight:1.75}}>{content.body}</article></>}{content.image&&<img alt={"Chapter page "+page} src={content.image} style={{maxWidth:"100%"}}/>}<div className="sr-actions"><button type="button" disabled={busy||page<=1} onClick={()=>open(page-1)}>Previous page</button>{!done&&<button type="button" disabled={busy} onClick={()=>page===content.total?finish():open(page+1)}>{busy?"Loading…":page===content.total?"Finish chapter":"Next page"}</button>}{done&&<button type="button" disabled={busy} onClick={restart}>Read again</button>}</div></>}{error&&<p role="alert">{error} <button type="button" disabled={busy} onClick={restart}>Start again</button></p>}</section>;
}
