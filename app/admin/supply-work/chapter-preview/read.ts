import {requireAdmin} from "@/lib/auth/authorization";
import {createClient} from "@/lib/supabase/server";
import {reviewPage,type PreviewQuery} from "@/lib/portal/editorial-preview";
export async function fetchEditorialPage(q:PreviewQuery){
 await requireAdmin();
 const db=await createClient();
 const r=await db.rpc("book_review_chapter_page",{p_item:q.item,p_revision:q.revision,p_delivery:q.delivery,p_page:q.page,p_manifest:q.manifest});
 return r.error?null:reviewPage(r.data,q);
}
