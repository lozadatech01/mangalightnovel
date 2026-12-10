export type PortalMode="customer"|"supplier"|"immersive";
export type Department="manga"|"anime"|"merch";
export type NavItem={href:string;label:string};
const supplierSections=["supplier","supply","application","messages","contracts","settlements","print-quotes","statements","payouts"];
export function portalMode(path:string,directSupplier:boolean,linkedType:string|null,department:Department):PortalMode{
 if(department==="manga"&&path.startsWith("/portal/read/"))return "immersive";
 const section=path.split("/")[2]??"";
 return directSupplier||linkedType!==null&&supplierSections.includes(section)?"supplier":"customer";
}
export function activePortalPath(path:string,href:string,mode:PortalMode){
 const route=href.split("?")[0];
 if(route==="/portal")return path==="/portal"||mode==="customer"&&path.startsWith("/portal/books/");
 if(route==="/portal/supplier/overview")return mode==="supplier"&&(path==="/portal"||path==="/portal/supplier"||path===route);
 return path===route||path.startsWith(route+"/")||route==="/portal/orders"&&path==="/portal/order-support"||route==="/portal/bag"&&path==="/portal/checkout";
}
export function customerItems(department:Department,query="",page=""):NavItem[]{
 if(department==="manga")return [{href:"/portal",label:"Browse"},{href:"/portal/library",label:"Library"},{href:"/portal/orders",label:"Orders"}];
 if(department==="anime")return [{href:"/portal",label:"Watch"},{href:"/portal/plan",label:"My plan"}];
 const search=new URLSearchParams();if(query)search.set("q",query);if(page)search.set("page",page);
 const suffix=search.size?"?"+search.toString():"";
 return [{href:"/portal"+suffix,label:"Shop"},{href:"/portal/bag"+suffix,label:"Bag"},{href:"/portal/orders",label:"Orders"}];
}
export function supplierItems(department:Department,workLabel:string){
 const primary:NavItem[]=[{href:"/portal/supplier/overview",label:"Overview"},{href:"/portal/supply",label:workLabel}];
 const business:NavItem[]=[{href:"/portal/contracts",label:"Contracts"},{href:"/portal/settlements",label:"Settlements"}];
 if(department==="manga"){business.unshift({href:"/portal/print-quotes",label:"Print quotes"});business.push({href:"/portal/statements",label:"Statements"},{href:"/portal/payouts",label:"Payouts"});}
 business.push({href:"/portal/application",label:"Application"});
 if(department==="manga"){primary.push({href:"/portal/messages",label:"Messages"});return {primary,secondary:business};}
 primary.push(...business.slice(0,2),{href:"/portal/messages",label:"Messages"},business.at(-1)!);
 return {primary,secondary:[] as NavItem[]};
}

export type SupplierGroup={label:string;items:NavItem[]};
export function mangaSupplierGroups(workLabel:string):SupplierGroup[]{
 return [
  {label:"Overview",items:[{href:"/portal/supplier/overview",label:"Activity"},{href:"/portal/application",label:"Account"}]},
  {label:workLabel,items:[{href:"/portal/supply",label:workLabel}]},
  {label:"Messages",items:[{href:"/portal/messages",label:"Messages"}]},
  {label:"Publishing",items:[{href:"/portal/print-quotes",label:"Print quotations"},{href:"/portal/contracts",label:"Print contracts"}]},
  {label:"Finance",items:[{href:"/portal/statements",label:"Royalty statements"},{href:"/portal/payouts",label:"Digital payouts"},{href:"/portal/settlements",label:"Print settlements"}]}
 ];
}
export function activeSupplierGroup(path:string,groups:SupplierGroup[]){
 return groups.find(g=>g.items.some(x=>activePortalPath(path,x.href,"supplier")));
}

// Author onboarding is one-time; its record remains accessible from the account menu.
export function authorWorkspaceGroups(status:string|null):SupplierGroup[]{
 if(status!=="verified")return [
  {label:"Getting started",items:[{href:"/portal/application",label:"Author application"}]},
  {label:"Messages",items:[{href:"/portal/messages",label:"Messages"}]}
 ];
 return mangaSupplierGroups("My titles").map(g=>g.label==="Overview"?{label:"Overview",items:[g.items[0]]}:g);
}

export function publisherWorkspaceGroups(status:string|null):SupplierGroup[]{
 return status==="verified"?mangaSupplierGroups("My titles").map(g=>g.label==="Overview"?{label:"Overview",items:[g.items[0]]}:g):authorWorkspaceGroups(status).map(g=>g.label==="Getting started"?{label:g.label,items:[{href:"/portal/application",label:"Publisher application"}]}:g);
}
export function mangaReaderGroups():SupplierGroup[]{
 return [
 {label:"Browse",items:[{href:"/portal",label:"Browse books"}]},
 {label:"Library",items:[{href:"/portal/library",label:"My library"}]},
 {label:"Orders",items:[{href:"/portal/orders",label:"Order history"},{href:"/portal/order-support",label:"Purchase support"}]}
 ];
}
export function activeWorkspaceItem(path:string,items:readonly NavItem[],mode:PortalMode){
 return items.find(x=>path===x.href.split("?")[0])??items.find(x=>activePortalPath(path,x.href,mode));
}
