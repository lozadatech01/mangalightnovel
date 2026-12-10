"use client";
import {useEffect,useRef,useState,useTransition,type FormEvent} from "react";
import {useRouter} from "next/navigation";
import {Search,X} from "lucide-react";
import {browseParams,bookstoreHref,normalizeFilters,type BookKind,type BookFormat} from "@/lib/books/bookstore";

type Filters={q:string;kind:BookKind;format:BookFormat};
export default function StoreFilters({query,kind,format,page,route="/portal",publicView=false}:{query:string;kind:BookKind;format:BookFormat;page:number;route?:"/portal"|"/books";publicView?:boolean}){
 const router=useRouter();
 const [draft,setDraft]=useState<Filters>({q:query,kind,format});
 const latest=useRef(draft);
 const timer=useRef<ReturnType<typeof setTimeout>|null>(null);
 const composing=useRef(false);
 const [pending,startTransition]=useTransition();
 const [debouncing,setDebouncing]=useState(false);
 const currentHref=bookstoreHref(browseParams(query,kind,format),null,page,route);

 const cancelTimer=()=>{if(timer.current!==null){clearTimeout(timer.current);timer.current=null;}};
 useEffect(()=>()=>{if(timer.current!==null)clearTimeout(timer.current);},[]);
 useEffect(()=>{
  if(pending||timer.current!==null||composing.current)return;
  const next={q:query,kind,format};
  latest.current=next;setDraft(old=>old.q===next.q&&old.kind===next.kind&&old.format===next.format?old:next);
 },[query,kind,format,currentHref,pending]);
 function change(next:Filters){latest.current=next;setDraft(next);}
 function apply(next:Filters,history:"replace"|"push"="replace"){
  cancelTimer();setDebouncing(false);
  const normalized=normalizeFilters(next);
  change(normalized);
  const href=bookstoreHref(browseParams(normalized.q,normalized.kind,normalized.format),null,1,route);
  if(href===currentHref&&!pending)return;
  startTransition(()=>{if(history==="push")router.push(href,{scroll:false});else router.replace(href,{scroll:false});});
 }
 function schedule(next:Filters){
  cancelTimer();change(next);
  if(composing.current)return;
  setDebouncing(true);
  timer.current=setTimeout(()=>{timer.current=null;apply(latest.current);},300);
 }
 function submit(event:FormEvent<HTMLFormElement>){event.preventDefault();apply(latest.current);}
 const busy=pending||debouncing;
 const hasFilters=!!draft.q||draft.kind!=="all"||draft.format!=="all";
 return <form action={route} method="get" onSubmit={submit} className="store-search-form">
  <div className="store-search-line">
   <label className="store-search-field"><span className="sr-only">Search by title</span><Search size={22} aria-hidden="true"/><input type="search" name="q" placeholder="Search titles" value={draft.q} maxLength={100} onChange={e=>schedule({...latest.current,q:e.target.value})} onCompositionStart={()=>{composing.current=true;cancelTimer();setDebouncing(false);}} onCompositionEnd={e=>{composing.current=false;schedule({...latest.current,q:e.currentTarget.value});}}/></label>
   <button className="sr-only" type="submit" tabIndex={-1}>Search</button>
  </div>
  <div className="store-filters">
   <label><span className="sr-only">Story type</span><select name="kind" value={draft.kind} onChange={e=>{const next={...latest.current,kind:e.target.value as BookKind};change(next);apply(next,"push");}}><option value="all">All stories</option><option value="MANGA">Manga</option><option value="LIGHT_NOVEL">Light novels</option></select></label>
   <label><span className="sr-only">Format</span><select name="format" value={draft.format} onChange={e=>{const next={...latest.current,format:e.target.value as BookFormat};change(next);apply(next,"push");}}><option value="all">All formats</option><option value="digital">Digital</option><option value="print">Print</option>{!publicView&&<option value="free">Free reading</option>}</select></label>
   {hasFilters&&<button type="button" className="store-reset" onClick={()=>{const next:Filters={q:"",kind:"all",format:"all"};change(next);apply(next,"push");}}><X size={15} aria-hidden="true"/>Clear filters</button>}
   <span className="store-filter-status" role="status" aria-live="polite">{busy?"Updating results…":""}</span>
  </div>
 </form>;
}
