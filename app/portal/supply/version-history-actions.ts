"use server";
import {requireSupplierPortal} from "@/lib/auth/authorization";
import {createAdminClient} from "@/lib/supabase/admin";
import {profiles} from "@/lib/portal/supply-profiles";
import {displayValue,optionalId,supplyLabel,type SupplyDetail,type SupplyField} from "@/lib/portal/supply-model";
import {compareSnapshots} from "@/lib/portal/version-comparison";
type Line={key:string;label:string;before:string;after:string};
type Fact={key:string;label:string;value:string};
export type VersionComparison={status:"ok";revision:number;head:number;changes:Line[];facts:Fact[]}|{status:"unavailable"|"changed"};
export async function compareTitleVersion(item:string,revision:number,expectedHead:number):Promise<VersionComparison>{
 const {user,account}=await requireSupplierPortal(true);
 if(!optionalId(item)||!Number.isSafeInteger(revision)||!Number.isSafeInteger(expectedHead)||revision<1||revision>=expectedHead||expectedHead>2147483647)return {status:"unavailable"};
 const db=createAdminClient(),profile=profiles[account.account_type];
 if(!db||!profile)return {status:"unavailable"};
 // Existing owner-checked RPC; never accept a client-supplied actor or arbitrary snapshot.
 const [old,latest]=await Promise.all([db.rpc("supplier_work_read",{p_actor:user.id,p_item:item,p_version:revision,p_page:1}),db.rpc("supplier_work_read",{p_actor:user.id,p_item:item,p_version:null,p_page:1})]);
 const previous:SupplyDetail|null=old.data?.selected??null,current:SupplyDetail|null=latest.data?.selected??null;
 if(old.error||latest.error||!previous||!current||previous.id!==item||current.id!==item||previous.revision!==revision)return {status:"unavailable"};
 if(current.revision!==expectedHead||current.head!==expectedHead||previous.head!==expectedHead)return {status:"changed"};
 const fields=new Map<string,SupplyField>(profile.fields.map(f=>[f.key,f]));
 const label=(key:string)=>key==="@title"?"Title":key==="@state"?"Submission status":fields.get(key)?.label??key.replace(/_/g," ");
 const value=(key:string,v:unknown):string=>{
  if(v===undefined||v===null||v==="")return "Not provided";
  if(key==="@state"&&(v==="draft"||v==="submitted"))return supplyLabel(v);
  const field=fields.get(key);
  if(field){
   if(typeof v==="string"&&field.choices?.[v])return field.choices[v];
   try{return displayValue(field,v as SupplyDetail["fields"][string])||"Not provided";}catch{/* Preserve unusual legacy values below. */}
  }
  return typeof v==="object"?JSON.stringify(v,null,2):String(v);
 };
 const changes=compareSnapshots(previous,current,profile.fields.map(f=>f.key)).map(x=>({key:x.key,label:label(x.key),before:value(x.key,x.before),after:value(x.key,x.after)}));
 const keys=[...new Set(["@title","@state",...profile.fields.map(f=>f.key),...Object.keys(previous.fields)])];
 const facts=keys.map(key=>({key,label:label(key),value:value(key,key==="@title"?previous.title:key==="@state"?previous.state:previous.fields[key])}));
 return {status:"ok",revision,head:expectedHead,changes,facts};
}
