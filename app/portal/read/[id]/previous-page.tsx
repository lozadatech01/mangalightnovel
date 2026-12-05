import {redirect} from "next/navigation";
import Link from "next/link";
import { requirePortal } from "@/lib/auth/authorization";
import Reader from "./reader";
export default async function Chapter({params}:{params:Promise<{id:string}>}) {
  const {account}=await requirePortal();
  if(account.account_type!=="reader")redirect("/portal");
  return <main className="sr-shell sp-panel press-reader"><Link href="/portal">Back to catalog</Link><h1>Read chapter</h1><Reader listing={(await params).id}/></main>;
}
