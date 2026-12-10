import {displayRecordTitle} from "@/lib/books/bookstore";
import {checkOrderPayment} from "@/app/portal/orders/payment-recovery";
import {xenditSandboxReady} from "@/lib/payments/xendit";
import Link from "next/link";
import {redirect} from "next/navigation";
import {requirePortal} from "@/lib/auth/authorization";
import {createAdminClient} from "@/lib/supabase/admin";
import {WorkspaceHeading,WorkspaceEmpty} from "@/app/components/workspace-heading";
import {pageNumber,price} from "@/lib/books/model";
import {checkoutReady} from "@/lib/payments/checkout";
import {resume} from "@/app/portal/books/[id]/actions";
import SubmitButton from "@/app/components/feedback/submit-button";
const states:Record<string,string>={pending:"Awaiting payment",expired:"Checkout expired",unlocked:"Available in library",paid:"Paid · awaiting dispatch",dispatched:"Dispatched",delivered:"Delivered",refund_due:"Refund required",refunded:"Refund confirmed"};
type Receipt={order_id:string;title:string;volume_number:number;format:string;qty:number;amount_centavos:number;refunded_centavos:number;payment_issue:boolean;access_unavailable?:boolean;created_at:string;status:string;expires_at:string;item_net:number;unit_tax:number;shipping:number};
export default async function Orders({searchParams}:{searchParams:Promise<{page?:string;notice?:string}>}){
 const {user,account}=await requirePortal();if(account.account_type!=="reader") redirect("/portal");
 const params=await searchParams;const page=pageNumber(params.page);
 const result=await createAdminClient()?.rpc("book_orders",{p_actor:user.id,p_page:page});const orders=!result?.error&&Array.isArray(result?.data)?result.data as Receipt[]:null;
 return <main className="sr-shell press-library ink-main reader-orders"><WorkspaceHeading title="Order history" eyebrow="Your purchases" description="Track digital access, printed-book deliveries and payment status." href="/portal/order-support" action="Purchase support"/>
 {params.notice&&<p role="status">{params.notice==="purchased"?"Purchase complete. Your order is saved. Digital purchases are available in your Library; printed orders appear below.":params.notice==="payment-updated"?"Payment records refreshed. Check the order and any refund status.":params.notice==="payment-pending"?"Payment is still pending. Check the same order again.":params.notice==="payment-ended"?"The payment provider reports that this checkout ended. Payment is not confirmed. If you were charged, do not pay again; contact support.":params.notice==="payment-unavailable"?"Payment could not be verified. If you already paid, do not pay again; check later or contact support.":params.notice==="pending"?"Payment is awaiting reconciliation. Check the order status before retrying.":params.notice==="changed"?"The offer or reservation changed. Check your library and order history.":params.notice==="unavailable"?"Online payment is unavailable.":"Check the order status below."}</p>}
 {!orders?<WorkspaceEmpty error title="Orders unavailable" description="Your order records could not be loaded." href={"/portal/orders?page="+page} action="Try again"/>:!orders.length?<WorkspaceEmpty title={page===1?"No purchases yet":"No orders on this page"} description="Your digital and printed-book purchases will appear here." href="/portal" action="Browse books"/>:<div className="ink-order-list">{orders.slice(0,24).map(o=><article className="ink-order" key={o.order_id}>
 <header className="ink-order-header"><div><h2>{displayRecordTitle(o.title)}</h2><p>Volume {o.volume_number} · {o.format==="digital"?"Digital":"Print"} · {o.qty} × {price(o.item_net+o.unit_tax)}</p></div><div className="ink-order-total"><strong>{price(o.amount_centavos)}</strong><span className="ink-order-state" data-state={o.payment_issue||o.access_unavailable?"attention":o.status}>{o.access_unavailable?"Access unavailable":states[o.status]??o.status}</span></div></header>
 {o.payment_issue && <p role="status">A payment needs review or a refund. The department can trace it using your order reference.</p>}
 <details className="ink-quiet-disclosure"><summary>Purchase details</summary><p>Order {o.order_id}</p><p>Items {price(o.item_net*o.qty)} · Tax {price(o.unit_tax*o.qty)} · Delivery {price(o.shipping)}</p><strong>Total {price(o.amount_centavos)}</strong>{o.refunded_centavos>0 && <p>Confirmed refunds {price(o.refunded_centavos)}</p>}</details>
 {["pending","expired"].includes(o.status)&&xenditSandboxReady()&&<form action={checkOrderPayment}><input type="hidden" name="order" value={o.order_id}/><SubmitButton pendingLabel="Checking payment…">Check payment status</SubmitButton></form>}
 {o.status==="pending"&&checkoutReady()&&<form action={resume}><input type="hidden" name="order" value={o.order_id}/><SubmitButton pendingLabel="Preparing payment…">Continue payment</SubmitButton></form>}
 {o.status==="unlocked"&&!o.access_unavailable&&<Link className="ink-main-primary" href="/portal/library">Open library →</Link>}<Link className="ink-main-secondary" href={"/portal/order-support?order="+o.order_id}>Get help with this purchase</Link></article>)}</div>}
 {(page>1||(orders?.length??0)>24)&&<nav className="sr-pages" aria-label="Order pages">{page>1&&<Link href={'?page='+(page-1)}>Previous</Link>}{orders&&orders.length>24&&<Link href={'?page='+(page+1)}>Next</Link>}</nav>}</main>;
}
