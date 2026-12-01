import {randomUUID} from "node:crypto";
import Link from "next/link";
import {notFound,redirect} from "next/navigation";
import {requirePortal} from "@/lib/auth/authorization";
import {createAdminClient} from "@/lib/supabase/admin";
import {payMongoCheckoutReady} from "@/lib/payments/paymongo";
import PurchaseForm from "./form";
import type {BookOffer} from "@/lib/books/model";
export default async function Edition({params}:{params:Promise<{id:string}>}){
 const {account}=await requirePortal();if(account.account_type!=="reader") redirect("/portal");
 const id=(await params).id;if(!/^[0-9a-f-]{36}$/i.test(id)) notFound();
 const r=await createAdminClient()?.rpc("book_offer",{p_edition:id});
 if(r?.error || !r) throw Error("Book offer unavailable");
 if(!r.data) notFound();
 const e=r.data as BookOffer;
 return <main className="sr-shell press-library"><Link className="sr-link" href="/portal">← Browse</Link><header className="sr-top"><div><h1>{e.title}</h1><p>Volume {e.volume_number} · {e.format==="print"?"Printed book":"Digital edition"}</p></div></header>
 <section className="sr-card"><h2>{e.format==="print"?"Order a printed copy":"Buy the digital volume"}</h2>
 <p>{e.format==="print"?"Available copies are held for 15 minutes during payment.":"Pay once to read this edition in your library."}</p>
 <PurchaseForm offer={e} order={randomUUID()} ready={payMongoCheckoutReady()}/></section></main>;
}
