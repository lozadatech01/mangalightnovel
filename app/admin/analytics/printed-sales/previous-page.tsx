import Link from "next/link";
import {requireAdmin} from "@/lib/auth/authorization";
import {createClient} from "@/lib/supabase/server";
import Filters from "./filters";
import {peso,validRange} from "./display";
import "./report.css";
import type {Edition} from "./filters";
type Row = {day:string;units:string;earned:string;credits:string};
export default async function PrintedSales({searchParams}:{searchParams:Promise<Record<string,string|string[]|undefined>>}) {
  await requireAdmin();
  const q=await searchParams;
  const today=new Date(Date.now()+8*3600000).toISOString().slice(0,10);
  const yesterday=new Date(Date.now()+8*3600000-86400000).toISOString().slice(0,10);
  const from=typeof q.from==="string"?q.from:yesterday;
  const to=typeof q.to==="string"?q.to:from;
  const edition=typeof q.edition==="string"?q.edition:"";
  const valid=validRange(from,to,today);
  const id=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(edition)?edition:null;
  const db=await createClient();
  const {data,error}=await db.rpc("printed_edition_report",{p_edition:valid?id:null,p_from:valid?from:yesterday,p_to:valid?to:yesterday});
  const editions:Edition[]=data?.catalog??[], rows:Row[]=data?.rows??[];
  const sums=rows.reduce((acc,r)=>({units:acc.units+BigInt(r.units),earned:acc.earned+BigInt(r.earned),credits:acc.credits+BigInt(r.credits)}),{units:BigInt(0),earned:BigInt(0),credits:BigInt(0)});
  return <main className="ink-directory"><Link href="/admin/analytics">All reports</Link><h1>Printed edition sales</h1>
    <Filters today={today} initial={{from,to,edition}} editions={editions}/>
    {error?<p role="alert">Sales evidence is unavailable. <a href="">Retry report</a></p>:!valid?null:!editions.length?<p>No printed editions are available.</p>:!id||data.coverage==="select"?<p>Select an edition to see its deliveries.</p>:data.coverage!=="verified"?<p>Sales are unavailable until every selected day is reconciled.</p>:<>
      <h2>{sums.units.toLocaleString("en-PH")} copies delivered</h2><p>Net item sales {peso(sums.earned-sums.credits)}</p>
      <div className="commercial-table" role="region" aria-label="Daily printed sales" tabIndex={0}><table><caption>Verified delivery and effective sales credits in Manila time</caption><thead><tr><th>Day</th><th>Copies</th><th>Item sales</th><th>Sales credits</th><th>Net sales</th></tr></thead><tbody>
      {rows.map(r=><tr key={r.day}><th scope="row">{r.day}</th><td>{r.units}</td><td>{peso(r.earned)}</td><td>{peso(r.credits)}</td><td>{peso(BigInt(r.earned)-BigInt(r.credits))}</td></tr>)}
      </tbody><tfoot><tr><th>Total</th><td>{sums.units.toString()}</td><td>{peso(sums.earned)}</td><td>{peso(sums.credits)}</td><td>{peso(sums.earned-sums.credits)}</td></tr></tfoot></table></div></>}</main>;
}
