export type AdminSection={label:string;href:string;items:readonly (readonly [string,string])[]};
export const editorialGroups:readonly AdminSection[]=[
 {label:"Overview",href:"/admin",items:[["/admin","Publishing overview"]]},
 {label:"Publishing",href:"/admin/supply-work",items:[["/admin/supply-work","Title submissions"],["/admin/supply-work?view=release","Digital releases"],["/admin/print-release","Print releases"],["/admin/catalog","Published books"]]},
 {label:"Suppliers",href:"/admin/relations",items:[["/admin/relations","Invitations & messages"],["/admin/onboarding/invite","Invite publisher"],["/admin/onboarding","Applications"],["/admin/supply-work?view=qualification","Supply qualification"],["/admin/contracts","Print contracts"]]},
 {label:"Reader care",href:"/admin/orders",items:[["/admin/orders","Print orders"],["/admin/order-support","Purchase support"],["/admin/access-remedies","Digital access remedies"],["/admin/payment-checks","Payment checks"],["/admin/refund-exceptions","Refund exceptions"]]},
 {label:"Accounts",href:"/admin/accounts",items:[["/admin/accounts","Account directory"]]},
 {label:"Finance",href:"/admin/reporting/finance",items:[["/admin/reporting/finance","Finance review"],["/admin/settlements","Print settlements"],["/admin/reporting/statements","Digital statements"],["/admin/reporting/payouts","Payouts"],["/admin/reporting","Reporting periods"],["/admin/disclosure-review","Disclosure review"]]},
 {label:"Intelligence",href:"/admin/intelligence",items:[["/admin/intelligence","Analysis overview"],["/admin/analytics","Reading OLAP"],["/admin/analytics/printed-sales","Printed edition sales"],["/admin/finance-cube","Edition sales OLAP"],["/admin/accounts?view=analysis","Account OLAP"],["/admin/supplier-activity","Supplier activity"],["/admin/opportunities","Opportunities"]]}
];
export function editorialLocation(path:string,view:string){
 const candidates=editorialGroups.flatMap(group=>group.items.map(item=>({group,item})));
 const exact=candidates.find(({item:[href]})=>{const [p,q]=href.split("?");return p===path&&q&&new URLSearchParams(q).get("view")===view;});
 const direct=exact??candidates.find(({item:[href]})=>href===path);
 const nested=direct??candidates.filter(({item:[href]})=>!href.includes("?")&&href!=="/admin"&&path.startsWith(href+"/")).sort((a,b)=>b.item[0].length-a.item[0].length)[0];
 return nested??{group:editorialGroups[1],item:editorialGroups[1].items[0]};
}
