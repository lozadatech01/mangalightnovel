import {redirect} from "next/navigation";
import CustomerCatalog from "@/app/components/customer-catalog";
import {requirePortal} from "@/lib/auth/authorization";
import {isSupplier} from "@/lib/portal/config";

export default async function DepartmentPortal({searchParams}:{searchParams:Promise<{error?:string;notice?:string;q?:string;page?:string;booksPage?:string;work?:string;kind?:string;format?:string;view?:string;sample?:string;chapter?:string}>}){
 const identity=await requirePortal();
 const {user,account}=identity;
 const kind=account.account_type;
 if(isSupplier(kind)){
  const p=await searchParams;
  if(p.notice==="submitted") redirect("/portal/application?notice=submitted");
  if(p.error) redirect("/portal/application?error=database");
  redirect("/portal/supply");
 }
 const params=await searchParams;
 return <CustomerCatalog id={user.id} displayName={account.display_name} query={params.q} page={params.page} booksPage={params.booksPage} work={params.work} kind={params.kind} format={params.format} view={params.view} demoAccount={String(user.app_metadata?.loxada_demo)==="true"} sample={params.sample} chapter={params.chapter} />;
}
