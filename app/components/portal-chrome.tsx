"use client";
import SwitchAccountLink from "@/app/components/switch-account-link";

import {createContext,useContext,useEffect,useRef,type ReactNode} from "react";
import {usePathname,useSearchParams} from "next/navigation";
import Link from "./workspace-link";
import SubmitButton from "./feedback/submit-button";
import {signOut} from "@/app/actions/auth";
import {departmentId,accountLabels,isSupplier,supplierWorkPanelName} from "@/lib/portal/config";
import {portalMode,activePortalPath,customerItems,supplierItems,mangaSupplierGroups,activeSupplierGroup,authorWorkspaceGroups,type NavItem} from "@/lib/portal/navigation-model";
const ChromeContext=createContext(false);
export function LocalPortalChrome({children}:{children:ReactNode}){return useContext(ChromeContext)?null:children;}
export function PortalContentOnly({children}:{children:ReactNode}){return useContext(ChromeContext)?children:null;}
type Identity={accountType:string;displayName:string;linkedType:string|null;switchDestination:string|null;applicationStatus:string|null};
export default function PortalChrome({children,identity}:{children:ReactNode;identity:Identity}){
 const path=usePathname(),query=useSearchParams();
 const accountMenu=useRef<HTMLDetailsElement>(null),businessMenu=useRef<HTMLDetailsElement>(null);
 useEffect(()=>{if(accountMenu.current)accountMenu.current.open=false;if(businessMenu.current)businessMenu.current.open=false;},[path]);
 const mode=portalMode(path,isSupplier(identity.accountType),identity.linkedType,departmentId);
 if(mode==="immersive")return <ChromeContext.Provider value={false}>{children}</ChromeContext.Provider>;
 const role=mode==="supplier"?(isSupplier(identity.accountType)?identity.accountType:identity.linkedType??identity.accountType):identity.accountType;
 const supplier=supplierItems(departmentId,supplierWorkPanelName(role)??"My work");
 const primary=mode==="supplier"?supplier.primary:customerItems(departmentId,query.get("q")??"",query.get("page")??"");
 const authorReady=role==="creator"&&identity.applicationStatus==="verified";
 const groups=mode==="supplier"?(role==="creator"?authorWorkspaceGroups(identity.applicationStatus):mangaSupplierGroups(supplierWorkPanelName(role)??"My titles")):null;
 const group=groups?activeSupplierGroup(path,groups):undefined;
 const item=(x:NavItem)=><Link key={x.href} href={x.href} aria-current={activePortalPath(path,x.href,mode)?"page":undefined}>{x.label}</Link>;
 const switchTo=mode==="supplier"&&!isSupplier(identity.accountType)?"/portal":mode==="customer"?identity.switchDestination:null;
 return <ChromeContext.Provider value={true}><div className="portal-workspace" data-mode={mode}>
  <a className="pc-skip" href="#portal-main">Skip to content</a>
  <header className="pc-header"><div className="pc-top">
   <Link className="pc-brand" href={mode==="supplier"?(role==="creator"?(authorReady?"/portal/supply":"/portal/application"):"/portal/supplier/overview"):"/portal"}>Loxada Ink</Link>
   <details ref={accountMenu} className="pc-account"><summary><span className="pc-person">{identity.displayName}</span><span className="pc-role">{accountLabels[role]??"Account"}</span></summary>
    <div className="pc-menu"><strong>{identity.displayName}</strong><small>{accountLabels[role]??"Account"}</small>{switchTo&&<Link href={switchTo}>{switchTo==="/portal"?"Switch to customer account":switchTo==="/invitation"?"Supplier invitation":"Switch to supplier account"}</Link>}{mode==="supplier"&&role==="creator"&&<Link href="/portal/application">{authorReady?"Account details":"Author application"}</Link>}<SwitchAccountLink/><form action={signOut}><SubmitButton pendingLabel="Signing out…">Sign out</SubmitButton></form></div>
   </details></div>
   <nav className="pc-nav" aria-label={mode==="supplier"?"Supplier workspace":"Customer workspace"}>{groups?groups.map(g=><Link key={g.label} href={g.items[0].href} data-selected={g===group} aria-current={g===group?(g.items.some(x=>activePortalPath(path,x.href,mode)&&x===g.items[0])?"page":"location"):undefined}>{g.label}</Link>):primary.map(item)}</nav>
   {group&&group.items.length>1&&<nav className="pc-subnav" aria-label={group.label+" sections"}>{group.items.map(item)}</nav>}
  </header>
  <div className="pc-content" id="portal-main" tabIndex={-1}>{children}</div>
 </div></ChromeContext.Provider>;
}
