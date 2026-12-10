"use client";
import {useEffect,useRef,useState,useTransition,type FormEvent} from "react";
import {useRouter} from "next/navigation";
import {Search,X} from "lucide-react";
import {browseParams,bookstoreHref,genres,genreLabel,type BookKind,type BookFormat,type BookGenre} from "@/lib/books/bookstore";
type Filters={q:string;kind:BookKind;format:BookFormat;genre:BookGenre};
export default function StoreFilters({query,kind,format,genre,page,route="/portal",publicView=false}:{query:string;kind:BookKind;format:BookFormat;genre:BookGenre;page:number;route?:"/portal"|"/books";publicView?:boolean}){
 const router=useRouter();
 const [draft,setDraft]=useState<Filters>({q:query,kind,format,genre});
 const latest=useRef(draft);
 const timer=useRef<ReturnType<typeof setTimeout>|null>(null);
 const composing=useRef(false);
 const [pending,startTransition]=useTransition();
 const [debouncing,setDebouncing]=useState(false);
 const currentHref=bookstoreHref(browseParams(query,kind,format,undefined,undefined,genre),null,page,route);
 function cancelTimer(){if(timer.current!==null){clearTimeout(timer.current);timer.current=null;}}
 useEffect(()=>()=>{if(timer.current!==null)clearTimeout(timer.current);},[]);
 useEffect(()=>{
  if(pending||timer.current!==null||composing.current)return;
  const next={q:query,kind,format,genre};
  latest.current=next;setDraft(old=>old.q===next.q&&old.kind===next.kind&&old.format===next.format&&old.genre===next.genre?old:next);
 },[query,kind,format,genre,currentHref,pending]);
 function change(next:Filters){latest.current=next;setDraft(next);}
 function apply(next:Filters,history:"replace"|"push"="replace"){
  cancelTimer();setDebouncing(false);
  const normalized=browseParams(next.q,next.kind,next.format,undefined,undefined,next.genre);
  change({q:normalized.q,kind:normalized.kind,format:normalized.format,genre:normalized.genre});
  const href=bookstoreHref(normalized,null,1,route);
  if(href===currentHref&&!pending)return;
  startTransition(()=>{if(history==="push")router.push(href,{scroll:false});else router.replace(href,{scroll:false});});
 }
 function schedule(next:Filters){cancelTimer();change(next);if(composing.current)return;setDebouncing(true);timer.current=setTimeout(()=>{timer.current=null;apply(latest.current);},300);}
 function submit(event:FormEvent<HTMLFormElement>){event.preventDefault();apply(latest.current);}
 function choose<K extends keyof Filters>(key:K,value:Filters[K]){apply({...latest.current,[key]:value},"push");}
 const hasFilters=!!draft.q||draft.kind!=="all"||draft.format!=="all"||draft.genre!=="all";
 const kinds=[["all","All stories"],["MANGA","Manga"],["LIGHT_NOVEL","Light novels"]] as const;
 const formats:ReadonlyArray<readonly [BookFormat,string]>=publicView?[["all","All formats"],["digital","Digital"],["print","Print"]]:[["all","All formats"],["digital","Digital"],["print","Print"],["free","Free reading"]];
 return <form action={route} method="get" onSubmit={submit} className="store-search-form">
  <div className="store-search-line"><label className="store-search-field"><span className="sr-only">Search by title</span><Search size={20} aria-hidden="true"/><input type="search" name="q" placeholder="Search titles" value={draft.q} maxLength={100} onChange={e=>schedule({...latest.current,q:e.target.value})} onCompositionStart={()=>{composing.current=true;cancelTimer();setDebouncing(false);}} onCompositionEnd={e=>{composing.current=false;schedule({...latest.current,q:e.currentTarget.value});}}/></label><button className="sr-only" type="submit" tabIndex={-1}>Search</button></div>
  <div className="store-filter-groups">
   <div className="store-chip-row" role="group" aria-label="Story type"><span className="store-chip-label">Story</span><div className="store-chip-list">{kinds.map(([value,label])=><button key={value} type="button" className="store-chip" aria-pressed={draft.kind===value} onClick={()=>choose("kind",value)}>{label}</button>)}</div></div>
   <div className="store-chip-row" role="group" aria-label="Format"><span className="store-chip-label">Format</span><div className="store-chip-list">{formats.map(([value,label])=><button key={value} type="button" className="store-chip" aria-pressed={draft.format===value} onClick={()=>choose("format",value)}>{label}</button>)}</div></div>
   <div className="store-chip-row" role="group" aria-label="Genre"><span className="store-chip-label">Genre</span><div className="store-chip-list">{genres.map(value=><button key={value} type="button" className="store-chip" aria-pressed={draft.genre===value} onClick={()=>choose("genre",value)}>{genreLabel(value)}</button>)}</div></div>
   <div className="store-filter-feedback">{hasFilters&&<button type="button" className="store-reset" onClick={()=>apply({q:"",kind:"all",format:"all",genre:"all"},"push")}><X size={15} aria-hidden="true"/>Clear filters</button>}<span className="store-filter-status" role="status" aria-live="polite">{pending||debouncing?"Updating results…":""}</span></div>
  </div>
 </form>;
}
