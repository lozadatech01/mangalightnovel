import {requireSupplierPortal} from "@/lib/auth/authorization";
import {createAdminClient} from "@/lib/supabase/admin";
import {optionalId,integer} from "@/lib/portal/supply-model";
export async function GET(request:Request){
 const {user,account}=await requireSupplierPortal(true);if(account.account_type!=="creator")return new Response(null,{status:404});
 const p=new URL(request.url).searchParams,item=optionalId(p.get("item")),volume=integer(p.get("volume"),10000),chapter=integer(p.get("chapter"),100),page=integer(p.get("pageNo"),1000),db=createAdminClient();
 if(!item||!volume||!chapter||!page||!db)return new Response(null,{status:404});
 const r=await db.rpc("author_draft_workspace",{p_actor:user.id,p_item:item,p_volume:volume,p_chapter:chapter,p_page:page});
 const selected=r.data?.selected;
 if(r.error||!selected?.image||selected.checksum!==p.get("digest"))return new Response(null,{status:404});
 const result=await db.storage.from("reading-pages").download(selected.image);
 if(result.error||!result.data)return new Response(null,{status:404});
 return new Response(result.data,{headers:{"Content-Type":"image/webp","Cache-Control":"private, no-store","X-Content-Type-Options":"nosniff"}});
}
