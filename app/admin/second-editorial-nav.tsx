"use client";
import Link from "@/app/components/workspace-link";
import {usePathname,useSearchParams} from "next/navigation";
const groups=[
 {label:"Overview",href:"/admin",items:[["/admin","Publishing overview"]]},
 {label:"Publishing",href:"/admin/supply-work",items:[["/admin/supply-work","Submissions"],["/admin/supply-work?view=qualification","Supplier qualifications"],["/admin/supply-work?view=release","Digital releases"],["/admin/catalog","Published books"],["/admin/orders","Print orders"],["/admin/payment-checks","Payment checks"],["/admin/print-release","Print releases"],["/admin/order-support","Purchase support"],["/admin/access-remedies","Digital access remedies"],["/admin/contracts","Print contracts"],["/admin/settlements","Print settlements"]]},
 {label:"Accounts",href:"/admin/accounts",items:[["/admin/accounts","Account directory"],["/admin/relations","Invitations & messages"],["/admin/onboarding/invite","Invite publisher"],["/admin/onboarding","Applications"]]},
 {label:"Intelligence",href:"/admin/intelligence",items:[["/admin/intelligence","Analysis overview"],["/admin/analytics","Reading OLAP"],["/admin/analytics/printed-sales","Printed edition sales"],["/admin/finance-cube","Edition sales OLAP"],["/admin/reporting","Reporting periods"],["/admin/reporting/statements","Digital statements"],["/admin/reporting/payouts","Payouts"],["/admin/accounts?view=analysis","Account OLAP"],["/admin/supplier-activity","Supplier activity"]]}
] as const;
export default function EditorialNav({rail=false}:{rail?:boolean}){
 const path=usePathname(),params=useSearchParams(),view=params.get("view")??"";
 const group=path==="/admin"?groups[0]:path==="/admin/accounts"&&view==="analysis"||path.startsWith("/admin/analytics")||path.startsWith("/admin/intelligence")||path.startsWith("/admin/supplier-activity")||path.startsWith("/admin/finance-cube")||path.startsWith("/admin/reporting")||path.startsWith("/admin/opportunities")||path.startsWith("/admin/disclosure-review")?groups[3]:path.startsWith("/admin/accounts")||path.startsWith("/admin/relations")||path.startsWith("/admin/onboarding")?groups[2]:groups[1];
 const active=(href:string)=>{const [p,q]=href.split("?");return path===p&&(!q?!(p==="/admin/supply-work"&&["qualification","release"].includes(view))&&!(p==="/admin/accounts"&&view==="analysis"):view===new URLSearchParams(q).get("view"))||!q&&(p==="/admin/relations"||p==="/admin/onboarding"||p==="/admin/accounts")&&path.startsWith(p+"/")&&path!=="/admin/onboarding/invite";};
 const sectionLinks=group.items.map(([href,label])=><Link key={href} href={href} aria-current={active(href)?"page":undefined}>{label}</Link>);
 return rail?<><nav className="ink-rev-rail" aria-label={group.label+" sections"}>{sectionLinks}</nav><details className="ink-section-menu" key={path+"?"+params.toString()}><summary>{group.items.find(([href])=>active(href))?.[1]??group.label+" sections"}</summary><nav aria-label={group.label+" sections"}>{sectionLinks}</nav></details></>:<nav className="ink-rev-nav" aria-label="Manga navigation">{groups.map(g=><Link key={g.label} href={g.href} aria-current={group===g?"page":undefined}>{g.label}</Link>)}</nav>;
}
