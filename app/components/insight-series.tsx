import Link from "next/link";
import { evaluate, type Month } from "@/lib/insights";
const fmt = (v:number)=>v.toLocaleString("en-PH",{maximumFractionDigits:1});
export default function InsightSeries({title,history,explore}:{title:string;history:Month[];explore:string}) {
 const {change,forecast}=evaluate(history);
 const peak=Math.max(1,...history.map(h=>h.value??0));
 return <section className="insight-series" aria-label={title}>
 <header><h2>{title}</h2><p>Six most recent closed Manila months. Only verified, available measures are used.</p></header>
 <div className="insight-modes">
 <section><h3>Descriptive <small>What happened?</small></h3><dl>{history.map(h=><div key={h.month}><dt>{h.month.slice(0,7)}</dt><dd>{h.value===null?"Unavailable":fmt(h.value)}{h.value!==null&&<span aria-hidden="true" className="insight-bar" style={{width:(h.value/peak*100)+"%"}}/>}</dd></div>)}</dl></section>
 <section><h3>Diagnostic <small>What changed?</small></h3>{change?<><strong>{change.delta>0?"+":""}{fmt(change.delta)}</strong><p>{fmt(change.previous)} → {fmt(change.latest)} {change.percent===null?"(previous month was zero)":"("+fmt(change.percent)+"%)"}. This compares outcomes, not proof of cause.</p></>:<p>Two consecutive verified months are required.</p>}<Link href={explore}>Explore contributors in OLAP →</Link></section>
 <section><h3>Predictive <small>What may happen?</small></h3>{forecast?<><strong>{fmt(forecast.value)}</strong><p>Next-month baseline: trailing three-month mean. Historical rolling absolute error: {fmt(forecast.mae)}. Three backtest observations; not a confidence interval.</p></>:<p>Unavailable until six consecutive verified months are present.</p>}</section>
 <section><h3>Prescriptive <small>What should we do?</small></h3>{!forecast||!change?<p>Establish complete reconciled history before recommending commercial changes.</p>:change.delta<0?<p>Investigate the largest declining segments in OLAP, check supply and availability, then compare possible interventions before committing resources.</p>:change.delta>0?<p>Review the growing segments and confirm rights, capacity and costs before expanding supply.</p>:<p>Review segment-level changes and monitor the baseline before changing procurement or pricing.</p>}<p><small>Rule-based review guidance, not automated approvals or spending.</small></p></section>
 </div></section>;
}
