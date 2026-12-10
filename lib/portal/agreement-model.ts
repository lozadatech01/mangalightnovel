export type OutlineRow={volume:number;chapter:number;saved:number;last_page:number};
export function preparedOutline(rows:OutlineRow[]){
 if(!rows.length||rows.length>100)return null;
 const sorted=[...rows].sort((a,b)=>a.chapter-b.chapter),volume=sorted[0].volume;
 if(!Number.isInteger(volume)||volume<1||volume>10000||sorted.some((r,i)=>r.volume!==volume||r.chapter!==i+1||!Number.isInteger(r.saved)||r.saved!==r.last_page||r.saved<1||r.saved>1000)||sorted.reduce((n,r)=>n+r.saved,0)>10000)return null;
 return {volume,pages:sorted.map(r=>r.saved).join(", ")};
}
export function agreementStage(a:{can_propose:boolean;offers:{response:string|null}[]}|null,error:boolean,ready:boolean,canReview:boolean){
 if(error||!a)return "Agreement unavailable";
 const latest=a.offers[0];
 if(!latest)return a.can_propose?"Propose publishing terms":"Awaiting publishing terms";
 if(latest.response==="changes_requested")return a.can_propose?"Revise publishing terms":"Awaiting revised terms";
 if(latest.response!=="accepted")return "Waiting for supplier acceptance";
 return !ready?"Waiting for complete delivery":canReview?"Review accepted terms and delivered files":"Awaiting authorized reviewer";
}
