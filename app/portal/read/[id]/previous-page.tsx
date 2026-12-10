import {redirect} from "next/navigation";
import Link from "next/link";
import { requirePortal } from "@/lib/auth/authorization";
import Reader,{type Checkpoint} from "./reader";
import {createAdminClient} from "@/lib/supabase/admin";
export default async function Chapter({params,searchParams}:{params:Promise<{id:string}>;searchParams:Promise<{open?:string}>}) {
  const {account,user}=await requirePortal();
  if(account.account_type!=="reader")redirect("/portal");
  const {id}=await params;
  const r=/^[0-9a-f-]{36}$/i.test(id)?await createAdminClient()?.rpc("reader_resume",{p_actor:user.id,p_listing:id}):null;
  const checkpoint:Checkpoint|null=!r?.error&&r?.data?r.data:null;
  return <main className="sr-shell sp-panel press-reader"><Link href="/portal/library">Back to Library</Link> · <Link href="/portal">Browse</Link><h1>Read chapter</h1><Reader key={user.id+":"+id} listing={id} checkpoint={checkpoint} autoOpen={(await searchParams).open==="1"}/></main>;
}
