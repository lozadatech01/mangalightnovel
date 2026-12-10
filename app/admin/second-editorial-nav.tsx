"use client";
import Link from "@/app/components/workspace-link";
import {usePathname,useSearchParams} from "next/navigation";
import {ChevronDown,ChevronRight} from "lucide-react";
import {editorialGroups,editorialLocation} from "@/lib/admin/navigation-model";
export default function EditorialNav({rail=false}:{rail?:boolean}){
 const path=usePathname(),params=useSearchParams();
 const {group,item}=editorialLocation(path,params.get("view")??"");
 const sectionLinks=group.items.map(([href,label])=><Link key={href} href={href} aria-current={item[0]===href?"page":undefined}>{label}<ChevronRight size={14} aria-hidden="true"/></Link>);
 return rail?group.items.length===1?null:<><nav className="ink-rev-rail" aria-label={group.label+" sections"}><h2>{group.label}</h2>{sectionLinks}</nav><details className="ink-section-menu" key={path+"?"+params.toString()}><summary><span>{group.label} / {item[1]}</span><ChevronDown size={17} aria-hidden="true"/></summary><nav aria-label={group.label+" sections"}>{sectionLinks}</nav></details></>:<nav className="ink-rev-nav" aria-label="Manga navigation">{editorialGroups.map(g=><Link key={g.label} href={g.href} aria-current={group===g?(path===g.href?"page":"location"):undefined}>{g.label}</Link>)}</nav>;
}
