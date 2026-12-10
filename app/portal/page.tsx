import SupplierPanel from "@/app/components/supplier-panel";
import {redirect} from "next/navigation";
import CustomerCatalog from "@/app/components/customer-catalog";
import {requirePortal} from "@/lib/auth/authorization";
import {isSupplier} from "@/lib/portal/config";

export default async function DepartmentPortal({searchParams}:{searchParams:Promise<{error?:string;notice?:string;q?:string;page?:string;booksPage?:string;work?:string;genre?:string;kind?:string;format?:string;view?:string;sample?:string;chapter?:string}>}){
 const identity=await requirePortal();
 const {user,account}=identity;
 const kind=account.account_type;
 if(isSupplier(kind)){
  const a=await identity.db.from("supplier_applications").select("status").eq("user_id",user.id).maybeSingle();
  if(a.error||a.data?.status!=="verified")redirect("/portal/application");
  if(kind==="creator")redirect("/portal/supply");
  const p=await searchParams;
  return <SupplierPanel identity={identity} description="Your titles, publication terms and correspondence." submitted={p.notice==="submitted"} failed={!!p.error}/>;
 }
 const params=await searchParams;
 return <CustomerCatalog id={user.id} displayName={account.display_name} query={params.q} page={params.page} booksPage={params.booksPage} work={params.work} genre={params.genre} kind={params.kind} format={params.format} view={params.view} demoAccount={String(user.app_metadata?.loxada_demo)==="true"} sample={params.sample} chapter={params.chapter} />;
}
