"use client";
import Link from "@/app/components/workspace-link";
import {usePathname,useSearchParams} from "next/navigation";
const groups=[
 {label:"Overview",href:"/admin",items:[["/admin","Publishing overview"]]},
 {label:"Publishing",href:"/admin/supply-work",items:[["/admin/supply-work","Submitted titles"],["/admin/supply-work?view=qualification","Supply qualification"],["/admin/supply-work?view=release","Digital releases"],["/admin/catalog","Published books"],["/admin/print-release","Print releases"]]},
 {label:"Suppliers",href:"/admin/relations",items:[["/admin/relations","Invitations & messages"],["/admin/onboarding/invite","Invite publisher"],["/admin/onboarding","Applications"],["/admin/contracts","Print contracts"],["/admin/settlements","Print settlements"]]},
 {label:"Reader care",href:"/admin/orders",items:[["/admin/orders","Print orders"],["/admin/payment-checks","Payment checks"],["/admin/order-support","Purchase support"],["/admin/access-remedies","Digital access remedies"],["/admin/refund-exceptions","Refund exceptions"]]},
 {label:"Accounts",href:"/admin/accounts",items:[["/admin/accounts","Account directory"]]},
 {label:"Intelligence",href:"/admin/intelligence",items:[["/admin/intelligence","Analysis overview"],["/admin/analytics","Reading OLAP"],["/admin/analytics/printed-sales","Printed edition sales"],["/admin/finance-cube","Edition sales OLAP"],["/admin/reporting","Reporting periods"],["/admin/reporting/finance","Finance review"],["/admin/reporting/statements","Digital statements"],["/admin/reporting/payouts","Payouts"],["/admin/accounts?view=analysis","Account OLAP"],["/admin/supplier-activity","Supplier activity"],["/admin/opportunities","Opportunities"],["/admin/disclosure-review","Disclosure review"]]}
] as const;
export default function EditorialNav({rail=false}:{rail?:boolean}){
 const path=usePathname(),params=useSearchParams(),view=params.get("view")??"";
 const within=(p:string)=>path===p||path.startsWith(p+"/");
 const group=path==="/admin"?groups[0]:(path==="/admin/accounts"&&view==="analysis")||["/admin/analytics","/admin/intelligence","/admin/supplier-activity","/admin/finance-cube","/admin/reporting","/admin/opportunities","/admin/disclosure-review"].some(within)?groups[5]:["/admin/relations","/admin/onboarding","/admin/contracts","/admin/settlements"].some(within)?groups[2]:["/admin/orders","/admin/payment-checks","/admin/order-support","/admin/access-remedies","/admin/refund-exceptions"].some(within)?groups[3]:within("/admin/accounts")?groups[4]:groups[1];
 const active=(href:string)=>{const [p,q]=href.split("?");return path===p&&(!q?!(p==="/admin/supply-work"&&["qualification","release"].includes(view))&&!(p==="/admin/accounts"&&view==="analysis"):view===new URLSearchParams(q).get("view"))||!q&&(p==="/admin/relations"||p==="/admin/onboarding"||p==="/admin/accounts")&&path.startsWith(p+"/")&&path!=="/admin/onboarding/invite";};
 const sectionLinks=group.items.map(([href,label])=><Link key={href} href={href} aria-current={active(href)?"page":undefined}>{label}</Link>);
 return rail?<><nav className="ink-rev-rail" aria-label={group.label+" sections"}>{sectionLinks}</nav><details className="ink-section-menu" key={path+"?"+params.toString()}><summary>{group.items.find(([href])=>active(href))?.[1]??group.label+" sections"}</summary><nav aria-label={group.label+" sections"}>{sectionLinks}</nav></details></>:<nav className="ink-rev-nav" aria-label="Manga navigation">{groups.map(g=><Link key={g.label} href={g.href} aria-current={group===g?"page":undefined}>{g.label}</Link>)}</nav>;
}
