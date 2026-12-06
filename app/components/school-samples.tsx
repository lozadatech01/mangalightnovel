import {createClient} from "@/lib/supabase/server";
import "./school-samples.css";
type Sample={id:string;title:string;summary:string;slug:string;kind:string;content:unknown};
export default async function SchoolSamples({search}:{search:string}){
 const db=await createClient();
 const {data,error}=await db.rpc("school_customer_samples",{p_query:search});
 if(error||!Array.isArray(data)||!data.length)return null;
 const rows=data as Sample[];
 return <section className="sr-card school-samples" aria-label="School demo previews"><header><p className="school-tag">School demonstration · Free preview</p><h2>Sample reading</h2><p>Original fiction to read in this classroom account. Not a commercial release.</p></header>
 {rows.map(s=><article key={s.id}><h3>{s.title}</h3><p>{s.summary}</p><Preview sample={s}/></article>)}</section>;
}
function Preview({sample}:{sample:Sample}){
 const c=sample.content as {chapters?:{title:string;text:string}[]}|null;
 if(sample.kind!=="text"||!Array.isArray(c?.chapters))return <p>Preview unavailable.</p>;
 return <div className="school-reader">{c.chapters.filter(x=>typeof x.title==="string"&&typeof x.text==="string").map((x,n)=><details key={n}><summary>{x.title} · Read sample</summary><div className="school-chapter">{x.text.split(/\n\n+/).map((p,j)=><p key={j}>{p}</p>)}</div></details>)}</div>;
}
