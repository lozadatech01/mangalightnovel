"use client";
import Link from "next/link";
import {usePathname} from "next/navigation";
import {useState} from "react";
import styles from "./workspace-tabs.module.css";

const mainLinks = [
  ["/admin/supply-work","Titles"], ["/admin/relations","Suppliers"],
  ["/admin/orders","Orders"], ["/admin/order-support","Support"], ["/admin/analytics","Reports"], ["/admin/accounts","Accounts"]
] as const;
const supplierViews = [
  ["/admin/relations","Contacts"], ["/admin/onboarding","Applications"],
  ["/admin/contracts","Print contracts"], ["/admin/settlements","Print settlements"],
  ["/admin/supplier-activity","Activity"]
] as const;
function includesPath(path:string,href:string) {return path===href || path.startsWith(href+"/");}

export default function SectionLinks() {
 const path=usePathname();
 const [open,setOpen]=useState(false);
 return <div className="v2-navigation">
   <button type="button" className="v2-menu" aria-expanded={open} aria-controls="desk-links" onClick={()=>setOpen(!open)}>Menu</button>
   <nav id="desk-links" className={open?"is-open":""} aria-label="Editorial navigation">
    {mainLinks.map(([href,label])=>{
      const active=href==="/admin/relations" ? supplierViews.some(([url])=>includesPath(path,url)) : includesPath(path,href);
      return <Link key={href} href={href} onClick={()=>setOpen(false)} aria-current={active?"page":undefined}>{label}</Link>;
    })}
   </nav>
 </div>;
}
export function SupplierTabs(){
 const path=usePathname();
 if (!supplierViews.some(([href])=>includesPath(path,href)) || path==="/admin/onboarding/invite" || path.startsWith("/admin/relations/")) return null;
 return <nav className={styles.tabs} aria-label="Supplier views">{supplierViews.map(([href,label])=>
  <Link key={href} href={href} aria-current={includesPath(path,href)?"page":undefined}>{label}</Link>)}</nav>;
}
