"use client";
import SwitchAccountLink from "@/app/components/switch-account-link";

import {createContext,useContext,useEffect,useRef,type ReactNode} from "react";
import {usePathname} from "next/navigation";
import Link from "./workspace-link";
import SubmitButton from "./feedback/submit-button";
import {signOut} from "@/app/actions/auth";
import {departmentId,accountLabels,isSupplier} from "@/lib/portal/config";
import {portalMode,activePortalPath,activeSupplierGroup,authorWorkspaceGroups,publisherWorkspaceGroups,mangaReaderGroups,activeWorkspaceItem,type NavItem} from "@/lib/portal/navigation-model";
const ChromeContext=createContext(false);
export function LocalPortalChrome({children}:{children:ReactNode}){return useContext(ChromeContext)?null:children;}
export function PortalContentOnly({children}:{children:ReactNode}){return useContext(ChromeContext)?children:null;}
type Identity={accountType:string;displayName:string;linkedType:string|null;switchDestination:string|null;applicationStatus:string|null};
export default function PortalChrome({children,identity}:{children:ReactNode;identity:Identity}){
 const path=usePathname();
 const accountMenu=useRef<HTMLDetailsElement>(null),businessMenu=useRef<HTMLDetailsElement>(null);
 useEffect(()=>{if(accountMenu.current)accountMenu.current.open=false;if(businessMenu.current)businessMenu.current.open=false;},[path]);
 const mode=portalMode(path,isSupplier(identity.accountType),identity.linkedType,departmentId);
 if(mode==="immersive")return <ChromeContext.Provider value={false}>{children}</ChromeContext.Provider>;
 const role=mode==="supplier"?(isSupplier(identity.accountType)?identity.accountType:identity.linkedType??identity.accountType):identity.accountType;
 const supplierReady=identity.applicationStatus==="verified";
 const groups=mode==="supplier"?(role==="creator"?authorWorkspaceGroups(identity.applicationStatus):publisherWorkspaceGroups(identity.applicationStatus)):mangaReaderGroups();
 const group=mode==="supplier"?activeSupplierGroup(path,groups):groups.find(g=>g.items.some(x=>activePortalPath(path,x.href,mode)));
 const selected=group?activeWorkspaceItem(path,group.items,mode):undefined;
 const item=(x:NavItem)=><Link key={x.href} href={x.href} aria-current={selected===x?"page":undefined}>{x.label}</Link>;
 const switchTo=mode==="supplier"&&!isSupplier(identity.accountType)?"/portal":mode==="customer"?identity.switchDestination:null;
 return <ChromeContext.Provider value={true}><div className="portal-workspace" data-mode={mode}>
  <a className="pc-skip" href="#portal-main">Skip to content</a>
  <header className="pc-header"><div className="pc-top">
   <Link className="pc-brand" href={mode==="supplier"?(supplierReady?(role==="creator"?"/portal/supply":"/portal/supplier/overview"):"/portal/application"):"/portal"}>MangaLightnovel</Link>
   <details ref={accountMenu} className="pc-account"><summary><span className="pc-person">{identity.displayName}</span><span className="pc-role">{accountLabels[role]??"Account"}</span></summary>
    <div className="pc-menu"><strong>{identity.displayName}</strong><small>{accountLabels[role]??"Account"}</small>{switchTo&&<Link href={switchTo}>{switchTo==="/portal"?"Switch to customer account":switchTo==="/invitation"?"Supplier invitation":"Switch to supplier account"}</Link>}{mode==="supplier"&&<Link href="/portal/application" aria-current={path==="/portal/application"?"page":undefined}>{supplierReady?"Account details":role==="creator"?"Author application":"Publisher application"}</Link>}{mode==="supplier"&&!supplierReady&&<details className="pc-records"><summary>Existing financial records</summary><Link href="/portal/statements">Royalty statements</Link><Link href="/portal/payouts">Digital payouts</Link><Link href="/portal/settlements">Print settlements</Link></details>}<SwitchAccountLink/><form action={signOut}><SubmitButton pendingLabel="Signing out…">Sign out</SubmitButton></form></div>
   </details></div>
   <nav className="pc-nav" aria-label={mode==="supplier"?"Supplier workspace":"Customer workspace"}>{groups.map(g=><Link key={g.label} href={g.items[0].href} data-selected={g===group} aria-current={g===group?(selected===g.items[0]&&path===selected.href?"page":"location"):undefined}>{g.label}</Link>)}</nav>
   {group&&group.items.length>1&&<nav className="pc-subnav" aria-label={group.label+" sections"}>{group.items.map(item)}</nav>}
  </header>
  <div className="pc-content" id="portal-main" tabIndex={-1}>{children}</div>
 </div></ChromeContext.Provider>;
}
