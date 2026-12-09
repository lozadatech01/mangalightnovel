export type TitleLifecycle={id:string;revision:number;feedback:boolean;digital:{state:string;volume:number;received_pages:number;expected_pages:number}|null;published_count:number;current_print:boolean;print_quote:boolean;print_contract:boolean};
export type TitleFilter="all"|"draft"|"progress"|"published"|"submitted";
export type TitlePresentation={label:string;detail:string;action:string;section:"details"|"rights"|"delivery"|null;tone:"neutral"|"attention"|"ready"|"published";progress:boolean;published:number};
export function presentTitle(state:"draft"|"submitted",row:TitleLifecycle|undefined,creator:boolean):TitlePresentation{
 const published=Number.isSafeInteger(row?.published_count)&&row!.published_count>=0?row!.published_count:0;
 const make=(label:string,action:string,detail="",section:TitlePresentation["section"]=null,tone:TitlePresentation["tone"]="neutral",progress=state==="submitted")=>({label,action,detail,section:creator?section:null,tone,progress,published});
 if(state==="draft")return make("Private draft","Continue draft","Not submitted",creator?"details":null,"neutral",false);
 if(!row)return make("Submitted","View submission","Current publishing status unavailable");
 if(row.feedback)return make("Clarification requested","Review feedback","Editorial team left feedback","rights","attention");
 const d=row.digital;
 if(d){
 switch(d.state){
 case "awaiting_pages":return make("Content delivery authorized","Deliver content",d.expected_pages>0?d.received_pages+" of "+d.expected_pages+" pages received":"Open authorized delivery","delivery","ready");
 case "awaiting_review":return make("Awaiting content review","View status","Required files received","delivery");
 case "approved":return make("Approved for release","View release","Waiting for publication","delivery","ready");
 case "scheduled":return make("Publication scheduled","View release","","delivery","ready");
 case "published":return make("Digital edition published","Manage title","","delivery","published",false);
 case "sale_ended":return make("Sale period ended","View release","","delivery","neutral",false);
 case "sales_paused":return make("Sales paused","View release","","delivery","attention",false);
 case "access_withdrawn":return make("Reading access withdrawn","View release","","delivery","attention",false);
 case "revoked":return make("Delivery permission revoked","View status","","delivery","attention");
 case "expired":return make("Permission or approval expired","View status","","delivery","attention");
 case "superseded":return make("Replaced submission","View status","","delivery");
 case "held":return make("Awaiting updated review","View status","","delivery","attention");
 default:return make("Submitted","View status","Current publishing status unavailable","delivery");
 }}
 if(row.current_print)return make("Print edition published","Manage title","","delivery","published",false);
 if(row.print_contract)return make("Print supply agreement recorded","View title","Print delivery and settlement are under Publishing");
 if(row.print_quote)return make("Print quotation submitted","View status","Awaiting procurement decision");
 return make(creator?"Awaiting rights review":"Awaiting catalog review","View status",creator?"Delivery opens after authorization":"Waiting for editorial authorization","delivery");
}
export function matchesTitleFilter(filter:TitleFilter,state:"draft"|"submitted",p:TitlePresentation){
 return filter==="all"||(filter==="draft"&&state==="draft")||(filter==="progress"&&p.progress)||(filter==="published"&&p.published>0)||(filter==="submitted"&&state==="submitted");
}
