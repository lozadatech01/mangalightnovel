"use client";
import Link from "next/link";
import {usePathname,useSearchParams} from "next/navigation";
const groups=[
 {label:"Publishing",href:"/admin/supply-work",items:[["/admin/supply-work","Submissions"],["/admin/supply-work?view=qualification","Supplier qualifications"],["/admin/supply-work?view=release","Digital releases"],["/admin/catalog","Published books"],["/admin/orders","Print orders"]]},
 {label:"Accounts",href:"/admin/accounts",items:[["/admin/accounts","Account directory"],["/admin/relations","Invitations & messages"],["/admin/onboarding/invite","Invite publisher"],["/admin/onboarding","Applications"]]},
 {label:"Intelligence",href:"/admin/intelligence",items:[["/admin/intelligence","Analysis overview"],["/admin/analytics","Reading OLAP"],["/admin/analytics/printed-sales","Printed edition sales"],["/admin/accounts?view=analysis","Account OLAP"],["/admin/supplier-activity","Supplier activity"]]}
] as const;
export default function EditorialNav({rail=false}:{rail?:boolean}){
 const path=usePathname(),params=useSearchParams(),view=params.get("view")??"";
 const group=path==="/admin/accounts"&&view==="analysis"||path.startsWith("/admin/analytics")||path.startsWith("/admin/intelligence")||path.startsWith("/admin/supplier-activity")?groups[2]:path.startsWith("/admin/accounts")||path.startsWith("/admin/relations")||path.startsWith("/admin/onboarding")?groups[1]:groups[0];
 const active=(href:string)=>{const [p,q]=href.split("?");return path===p&&(!q?!(p==="/admin/supply-work"&&["qualification","release"].includes(view))&&!(p==="/admin/accounts"&&view==="analysis"):view===new URLSearchParams(q).get("view"))||!q&&(p==="/admin/relations"||p==="/admin/onboarding"||p==="/admin/accounts")&&path.startsWith(p+"/")&&path!=="/admin/onboarding/invite";};
 return rail?<nav className="ink-rev-rail" aria-label={group.label+" sections"}>{group.items.map(([href,label])=><Link key={href} href={href} aria-current={active(href)?"page":undefined}>{label}</Link>)}</nav>:<nav className="ink-rev-nav" aria-label="Manga navigation">{groups.map(g=><Link key={g.label} href={g.href} aria-current={group===g?"page":undefined}>{g.label}</Link>)}</nav>;
}
