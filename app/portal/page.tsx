import {redirect} from "next/navigation";
import CustomerCatalog from "@/app/components/customer-catalog";
import {requirePortal} from "@/lib/auth/authorization";
import {isSupplier} from "@/lib/portal/config";

export default async function DepartmentPortal({searchParams}:{searchParams:Promise<{error?:string;notice?:string;q?:string;page?:string;booksPage?:string}>}){
 const identity=await requirePortal();
 const {user,account}=identity;
 const kind=account.account_type;
 if(isSupplier(kind)){
  const p=await searchParams;
  if(p.notice==="submitted") redirect("/portal/application?notice=submitted");
  if(p.error) redirect("/portal/application?error=database");
  const {data,error}=await identity.db.from("supplier_applications").select("status").eq("user_id",user.id).maybeSingle();
  redirect(!error&&data?.status==="verified"?"/portal/supply":"/portal/application");
 }
 const params=await searchParams;
 return <CustomerCatalog id={user.id} displayName={account.display_name} query={params.q} page={params.page} booksPage={params.booksPage} />;
}
