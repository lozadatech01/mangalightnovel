import {previewQuery,reviewImage} from "@/lib/portal/editorial-preview";
import {fetchEditorialPage} from "../read";
import {createAdminClient} from "@/lib/supabase/admin";
export const dynamic="force-dynamic";
export const runtime="nodejs";
const headers={"Cache-Control":"private, no-store, max-age=0","X-Content-Type-Options":"nosniff"};
const unavailable=()=>new Response("Page unavailable",{status:404,headers});
export async function GET(request:Request){
 const params=new URL(request.url).searchParams;
 const q=previewQuery(Object.fromEntries(params));
 if(!q||["item","revision","delivery","page","manifest"].some(k=>params.getAll(k).length!==1))return unavailable();
 const r=await fetchEditorialPage(q);
 if(!r||r.kind!=="MANGA"||!r.image_key)return unavailable();
 const db=createAdminClient();
 if(!db)return unavailable();
 const result=await db.storage.from("reading-pages").download(r.image_key);
 if(result.error||!result.data||result.data.size<12||result.data.size>8*1024*1024)return unavailable();
 const body=await result.data.arrayBuffer();
 if(!reviewImage(new Uint8Array(body),r.checksum))return unavailable();
 return new Response(body,{headers:{...headers,"Content-Type":"image/webp","Content-Disposition":"inline"}});
}
