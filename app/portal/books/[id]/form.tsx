"use client";
import {useState} from "react";
import {checkout} from "./actions";
import SubmitButton from "@/app/components/feedback/submit-button";
import {price,type BookOffer} from "@/lib/books/model";
export default function PurchaseForm({offer:e,order,ready,school=false}:{offer:BookOffer;order:string;ready:boolean;school?:boolean}){
 const [qty,setQty]=useState(1);
 return <form action={checkout} className="sp-form">
 <input type="hidden" name="school" value={school?"yes":"no"}/><input type="hidden" name="edition" value={e.edition_id}/><input type="hidden" name="order" value={order}/><input type="hidden" name="revision" value={e.offer_revision}/><input type="hidden" name="format" value={e.format}/>
 {e.format==="print"?<><label>Quantity<input type="number" name="qty" min={1} max={e.max_qty} required value={qty||""} onChange={ev=>setQty(Number(ev.target.value))}/></label>
 {ready && !school && <fieldset><legend>Delivery within the Philippines</legend>{([
 ["first","First name","given-name"],["last","Last name","family-name"],["line","Street address","street-address"],["city","City or municipality","address-level2"],["province","Province or region","address-level1"],["postal","Postal code","postal-code"],["phone","Contact number","tel"]
 ] as const).map(([key,label,auto])=><label key={key}>{label}<input name={key} type={key==="phone"?"tel":"text"} autoComplete={auto} maxLength={key==="postal"?4:160} pattern={key==="postal"?"[0-9]{4}":key==="phone"?"\\+?[0-9]{10,13}":undefined} required/></label>)}</fieldset>}</>:<input type="hidden" name="qty" value={1}/>}
 <dl className="sr-facts"><div><dt>Item subtotal</dt><dd>{price(e.item_net*qty)}</dd></div><div><dt>Sales tax</dt><dd>{price(e.unit_tax*qty)}</dd></div>
 {e.format==="print" && <div><dt>Delivery</dt><dd>{price(e.shipping)}</dd></div>}<div><dt>Total</dt><dd aria-live="polite">{price((e.item_net+e.unit_tax)*qty+e.shipping)}</dd></div></dl>
 {ready?<SubmitButton pendingLabel="Preparing payment…">{school?"Simulate payment":"Continue to payment"}</SubmitButton>:<p role="status">{e.school_demo?"This classroom offer requires an eligible school demonstration account.":"Online payment is currently unavailable."}</p>}
 </form>;
}
