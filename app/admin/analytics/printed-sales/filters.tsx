"use client";
import {useState,useTransition} from "react";
import {usePathname,useRouter} from "next/navigation";
import {validRange} from "./display";

export type Edition = {id:string;work:string;title:string;volume:number;volume_id:string;revision:number};
type Scope = {from:string;to:string;edition:string};
export default function Filters({initial,today,single,editions,subject}:{initial:Scope;today:string;single?:boolean;editions?:Edition[];subject?:string}) {
  const [draft,setDraft] = useState(initial);
  const current=editions?.find(e=>e.id===initial.edition);
  const [work,setWork]=useState(current?.work??"");
  const [volume,setVolume]=useState(current?.volume_id??"");
  const serverScope=JSON.stringify(initial);
  const [previous,setPrevious]=useState(serverScope);
  if(serverScope!==previous){
    setPrevious(serverScope);
    setDraft(initial);
    if(current){setWork(current.work);setVolume(current.volume_id);}
  }
  const route=usePathname(),router=useRouter();
  const [pending,startTransition] = useTransition();
  const change=(patch:Partial<Scope>)=>{
    const next={...draft,...patch};
    if(single) next.to=next.from;
    setDraft(next);
    if(!validRange(next.from,next.to,today)) return;
    const q=new URLSearchParams({from:next.from,to:next.to});
    if(subject) q.set("subject",subject);
    if(next.edition) q.set("edition",next.edition);
    startTransition(()=>router.push(route+"?"+q,{scroll:false}));
  };
  return <section aria-label="Report filters" className="commercial-filters">
    {editions && <>
      <label>Title<select value={work} onChange={e=>{const chosen=e.target.value;setWork(chosen);setVolume("");change({edition:""});}}>
        <option value="">Choose a title</option>{[...new Map(editions.map(e=>[e.work,e.title])).entries()].map(([id,label])=><option key={id} value={id}>{label}</option>)}
      </select></label>
      <label>Volume<select value={volume} disabled={!work} onChange={e=>{setVolume(e.target.value);change({edition:""});}}>
        <option value="">Choose a volume</option>{[...new Map(editions.filter(e=>e.work===work).map(e=>[e.volume_id,e.volume])).entries()].map(([id,n])=><option key={id} value={id}>Volume {n}</option>)}
      </select></label>
      <label>Printed edition<select value={draft.edition} disabled={!volume} onChange={e=>change({edition:e.target.value})}>
        <option value="">Choose an edition</option>{editions.filter(e=>e.volume_id===volume).map(e=><option key={e.id} value={e.id}>Revision {e.revision} · {e.id}</option>)}
      </select></label>
    </>}
    <label>{single?"Manila day":"From"}<input type="date" value={draft.from} max={today} required onChange={e=>change({from:e.target.value})}/></label>
    {!single && <label>Through<input type="date" value={draft.to} max={today} required onChange={e=>change({to:e.target.value})}/></label>}
    <span role="status">{!validRange(draft.from,draft.to,today)?"Choose valid Manila dates in order, up to 366 days through today.":pending?"Updating report…":""}</span>
  </section>;
}
