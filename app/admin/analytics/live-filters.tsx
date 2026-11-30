"use client";

import { useState, useTransition } from "react";
import { useRouter } from "next/navigation";
import { breakdownLabels, engagementUrl, engagementView, kindLabels, measureLabels, timeLevels, type EngagementCatalog, type EngagementView } from "@/lib/admin/title-engagement-model";
import styles from "./title-engagement.module.css";

const axes = [...timeLevels.map(level=>["time:"+level,level[0].toUpperCase()+level.slice(1)]),
  ...Object.entries(breakdownLabels).map(([id,label])=>["content:"+id,label])];

export default function LiveFilters({view,catalog,from,to,latestMonth,comparisonOpen,now}:{view:EngagementView;catalog:EngagementCatalog|null;
  from:string;to:string;latestMonth:string;comparisonOpen:boolean;now:string}) {
  const router=useRouter();
  const [pending,startTransition]=useTransition();
  const initial={...view,fromMonth:from,toMonth:to};
  const serverKey=engagementUrl(view);
  const [previous,setPrevious]=useState(serverKey);
  const [draft,setDraft]=useState(initial);
  if(previous!==serverKey) {
    setPrevious(serverKey);
    if(!pending) setDraft(initial);
  }
  const time="time:"+draft.level,content="content:"+draft.breakdown;
  const rows=draft.pivot ? time : content;
  const columns=draft.pivot ? content : time;
  const titles=(catalog?.titles??[]).filter(t=>(!draft.publisherScope||t.scopes.includes(draft.publisherScope))&&(!draft.kind||t.kind===draft.kind));
  function change(patch:Partial<EngagementView>) {
    const next={...draft,...patch,page:1};
    if ("publisherScope" in patch || "kind" in patch) {
      if(catalog && !catalog.titles.some(t=>t.id===next.work && (!next.publisherScope||t.scopes.includes(next.publisherScope)) && (!next.kind||t.kind===next.kind))) next.work=null;
    }
    const url=new URL(engagementUrl(next),"https://local.invalid");
    // The parser owns the server and browser month bounds, including the 12-month cap.
    const parsed=engagementView({...Object.fromEntries(url.searchParams),fromMonth:next.fromMonth,toMonth:next.toMonth},new Date(now));
    setDraft({...next,rangeError:parsed.rangeError});
    if(parsed.rangeError) return;
    if(comparisonOpen || document.querySelector("details[data-reading-comparison]")?.hasAttribute("open")) url.searchParams.set("compare","yes");
    startTransition(()=>router.replace(url.pathname+url.search+url.hash,{scroll:false}));
  }
  function axis(side:"rows"|"columns",value:string) {
    let r=side==="rows"?value:rows;
    let c=side==="columns"?value:columns;
    if(r.split(":")[0]===c.split(":")[0]) {
      if(side==="rows") c=rows; else r=columns;
    }
    const pivot=r.startsWith("time:");
    const level=(pivot?r:c).slice(5) as EngagementView["level"];
    change({pivot,level,breakdown:(pivot?c:r).slice(8) as EngagementView["breakdown"],focus:level===draft.level?draft.focus:null});
  }
  return <div className={styles.settings}>
    <fieldset className={styles.layout}><legend>Group reading results</legend>
      <label>List by<select name="rows" value={rows} onChange={e=>axis("rows",e.target.value)}>{axes.map(([v,l])=><option key={v} value={v}>{l}</option>)}</select></label>
      <label>Compare across<select name="columns" value={columns} onChange={e=>axis("columns",e.target.value)}>{axes.map(([v,l])=><option key={v} value={v}>{l}</option>)}</select></label>
      <label>Reading measure<select name="measure" value={draft.measure} onChange={e=>change({measure:e.target.value as EngagementView["measure"]})}>
        {Object.entries(measureLabels).map(([v,l])=><option key={v} value={v}>{l}</option>)}</select></label>
      <label className={styles.totals}><input name="totals" type="checkbox" checked={draft.showTotals} onChange={e=>change({showTotals:e.target.checked})}/> Include table totals</label>
    </fieldset>
    <details className={styles.filters} open={view.rangeError || view.publisherScope || view.work || view.kind ? true : undefined}>
      <summary>Time period, publisher and title</summary>
      <div className={styles.filterFields}>
        <label>First month<input type="month" name="fromMonth" required max={latestMonth} value={draft.fromMonth} aria-invalid={!!draft.rangeError} aria-describedby="reading-month-help" onChange={e=>change({fromMonth:e.target.value,focus:null})}/></label>
        <label>Last month<input type="month" name="toMonth" required max={latestMonth} value={draft.toMonth} aria-invalid={!!draft.rangeError} aria-describedby="reading-month-help" onChange={e=>change({toMonth:e.target.value,focus:null})}/></label>
        <p id="reading-month-help" role="status" className="sr-note">{draft.rangeError || "Up to 12 months, Manila time."}</p>
        <label>Publisher<select name="publisherScope" value={draft.publisherScope??""} disabled={!catalog?.publishers.length&&!draft.publisherScope}
          onChange={e=>change({publisherScope:e.target.value||null})}><option value="">All publishers</option>
          {draft.publisherScope && !catalog?.publishers.some(p=>p.id===draft.publisherScope) && <option value={draft.publisherScope}>Publisher unavailable</option>}
          {catalog?.publishers.map(p=><option key={p.id} value={p.id}>{p.label}</option>)}</select></label>
        <label>Title<select name="work" value={draft.work??""} disabled={!titles.length&&!draft.work} onChange={e=>change({work:e.target.value||null})}><option value="">All titles</option>
          {draft.work && !titles.some(t=>t.id===draft.work) && <option value={draft.work}>Title unavailable</option>}
          {titles.map(t=><option key={t.id} value={t.id}>{t.label}</option>)}</select></label>
        <label>Content type<select name="kind" value={draft.kind??""} onChange={e=>change({kind:(e.target.value||null) as EngagementView["kind"]})}>
          <option value="">All content types</option>{Object.entries(kindLabels).map(([k,l])=><option key={k} value={k}>{l}</option>)}</select></label>
      </div>
    </details>
    <span role="status" aria-live="polite">{pending ? "Updating reading results…" : ""}</span>
  </div>;
}
