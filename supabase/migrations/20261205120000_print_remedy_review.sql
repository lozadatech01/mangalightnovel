-- Routine full unshipped print cancellation and full inspected return; original evidence only.
alter table book_sales.support_request drop constraint support_request_kind_check, add constraint support_request_kind_check check(kind in ('digital_access','payment','delivery','return','cancel'));
alter table book_sales.support_request drop constraint support_request_closure_check, add constraint support_request_closure_check check(closure in ('reader_confirmed','withdrawn','refund_confirmed'));
create table book_sales.print_remedy_proposal(id uuid primary key default gen_random_uuid(),request_id uuid not null unique references book_sales.support_request(id),order_id uuid not null unique references book_sales.orders(order_id),snapshot jsonb not null,proposer uuid not null,evidence_ref text not null,created_at timestamptz not null default clock_timestamp());
create table book_sales.print_remedy_review(proposal_id uuid primary key references book_sales.print_remedy_proposal(id),reviewer uuid not null,approved boolean not null,evidence_ref text not null,reviewed_at timestamptz not null default clock_timestamp());
create table book_sales.print_remedy_receipt(proposal_id uuid primary key references book_sales.print_remedy_proposal(id),refund_id uuid not null unique references book_sales.refunds(refund_id),credit_id uuid unique references book_sales.sale_credits(credit_id));
alter table book_sales.print_remedy_proposal enable row level security;
alter table book_sales.print_remedy_review enable row level security;
alter table book_sales.print_remedy_receipt enable row level security;
revoke all on book_sales.print_remedy_proposal,book_sales.print_remedy_review,book_sales.print_remedy_receipt from public,anon,authenticated,service_role;
create function book_sales.print_remedy_snapshot(p_request uuid) returns jsonb language sql stable set search_path='' as $$
select jsonb_build_object('kind',r.kind,'request',r.id,'order',o.order_id,'edition',o.edition_id,'provider',p.provider,'charge',p.charge,'qty',o.qty,'amount',(case when r.kind='cancel' then o.amount_centavos else (o.item_net::bigint+o.unit_tax)*o.qty end)::text,'net_credit',(case when r.kind='return' then o.item_net::bigint*o.qty else 0 end)::text,'allocations',(select jsonb_agg(jsonb_build_array(a.lot_id,a.qty) order by a.lot_id) from book_sales.allocations a where a.order_id=o.order_id),'inspection',rt.return_id,'inspection_ref',rt.inspection_ref,'received_at',rt.received_at,'sellable',rt.sellable_units)
from book_sales.support_request r join book_sales.orders o on o.order_id=r.order_id join book_sales.editions e on e.edition_id=o.edition_id
join book_sales.payments p on p.order_id=o.order_id
left join book_sales.shipments s on s.order_id=o.order_id
left join book_sales.deliveries d on d.shipment_id=s.shipment_id
left join book_sales.returns rt on rt.delivery_id=d.event_id
where r.id=p_request and r.closed_at is null and e.format='print' and p.outcome='committed' and p.currency='PHP' and p.amount=o.amount_centavos
and (select count(*) from book_sales.payments x where x.order_id=o.order_id)=1
and not exists(select 1 from book_sales.refunds x where x.order_id=o.order_id)
and not exists(select 1 from book_sales.sale_credits x where x.order_id=o.order_id)
and not exists(select 1 from book_sales.support_request x where x.order_id=o.order_id and x.id<>r.id and x.kind in ('cancel','return') and x.closed_at is null)
and (select sum(a.qty) from book_sales.allocations a where a.order_id=o.order_id)=o.qty
and ((r.kind='cancel' and o.status='paid' and s.shipment_id is null and o.amount_centavos between 1 and 200000)
or (r.kind='return' and o.status='delivered' and (o.item_net::bigint+o.unit_tax)*o.qty between 1 and 200000 and s.qty=o.qty and d.qty=o.qty and rt.received_units=o.qty
and (select count(*) from book_sales.shipments x where x.order_id=o.order_id)=1
and (select count(*) from book_sales.deliveries x where x.shipment_id=s.shipment_id)=1
and (select count(*) from book_sales.returns x where x.delivery_id=d.event_id)=1
and d.delivered_at<=r.created_at and r.created_at<=rt.received_at and rt.received_at<=statement_timestamp()
and ((r.created_at at time zone 'Asia/Manila')::date-(d.delivered_at at time zone 'Asia/Manila')::date) between 0 and 7))
$$;
create function public.book_propose_print_remedy(p_request uuid,p_evidence text) returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=commercial_work.admin(); oid uuid; snap jsonb; saved uuid;
begin
 if not commercial_work.allowed(actor,'payment') then raise insufficient_privilege;end if;
 if length(btrim(coalesce(p_evidence,''))) not between 1 and 200 then raise exception 'Evidence required';end if;
 select order_id into strict oid from book_sales.support_request where id=p_request;
 perform 1 from book_sales.orders where order_id=oid for update;
 snap:=book_sales.print_remedy_snapshot(p_request);
 if snap is null then raise exception 'Exact routine print remedy unavailable';end if;
 insert into book_sales.print_remedy_proposal(request_id,order_id,snapshot,proposer,evidence_ref) values(p_request,oid,snap,actor,btrim(p_evidence)) returning id into saved;
 return saved;
end $$;
create function public.book_review_print_remedy(p_id uuid,p_approved boolean,p_evidence text) returns void language plpgsql security definer set search_path='' as $$
declare actor uuid:=commercial_work.admin(); p book_sales.print_remedy_proposal;
begin
 if not commercial_work.allowed(actor,'finance') then raise insufficient_privilege;end if;
 if p_approved is null or length(btrim(coalesce(p_evidence,''))) not between 1 and 200 then raise exception 'Evidence required';end if;
 select * into strict p from book_sales.print_remedy_proposal where id=p_id;
 perform 1 from book_sales.orders where order_id=p.order_id for update;
 if actor=p.proposer or (p_approved and (not commercial_work.allowed(p.proposer,'payment') or book_sales.print_remedy_snapshot(p.request_id) is distinct from p.snapshot)) then raise exception 'Independent current review required';end if;
 insert into book_sales.print_remedy_review values(p.id,actor,p_approved,btrim(p_evidence),clock_timestamp());
end $$;
create function public.book_inspect_print_return(p_request uuid,p_id uuid,p_delivery uuid,p_at timestamptz,p_units integer,p_sellable integer,p_evidence text) returns boolean language plpgsql security definer set search_path='' as $$
declare actor uuid:=commercial_work.admin(); r book_sales.support_request;
begin
 if not commercial_work.allowed(actor,'acceptance') then raise insufficient_privilege;end if;
 if p_id is null or p_delivery is null or p_at is null or p_units is null or p_sellable is null or p_sellable not between 0 and p_units or length(btrim(coalesce(p_evidence,''))) not between 3 and 160 then return false;end if;
 select * into strict r from book_sales.support_request where id=p_request and kind='return';
 perform 1 from book_sales.orders where order_id=r.order_id for update;
 select * into strict r from book_sales.support_request where id=p_request and closed_at is null;
 if p_at<r.created_at or not exists(select 1 from book_sales.deliveries d join book_sales.shipments s on s.shipment_id=d.shipment_id where d.event_id=p_delivery and s.order_id=r.order_id) then return false;end if;
 return book_sales.receive_return(p_id,p_delivery,p_at,p_units,p_sellable,btrim(p_evidence));
end $$;
create function book_sales.print_remedy_gate() returns trigger language plpgsql security definer set search_path='' as $$
declare p book_sales.print_remedy_proposal; v book_sales.print_remedy_review; candidate uuid;
begin
 if not exists(select 1 from book_sales.payments x join book_sales.orders o on o.order_id=x.order_id join book_sales.editions e on e.edition_id=o.edition_id where x.order_id=new.order_id and x.provider=new.provider and x.charge=new.charge and x.outcome='committed' and e.format='print') then return new;end if;
 perform 1 from book_sales.orders where order_id=new.order_id for update;
 select * into p from book_sales.print_remedy_proposal where order_id=new.order_id;
 select r.id into candidate from book_sales.support_request r where r.order_id=new.order_id and book_sales.print_remedy_snapshot(r.id) is not null;
 if p.id is not null or candidate is not null then
  select * into v from book_sales.print_remedy_review where proposal_id=p.id;
  if p.id is null or v.approved is distinct from true or book_sales.print_remedy_snapshot(p.request_id) is distinct from p.snapshot or new.provider is distinct from p.snapshot->>'provider' or new.charge is distinct from p.snapshot->>'charge' or new.amount_centavos is distinct from (p.snapshot->>'amount')::bigint or new.confirmed_at<v.reviewed_at or length(btrim(coalesce(new.provider_ref,''))) not between 1 and 200 or length(btrim(coalesce(new.evidence,''))) not between 1 and 500 then raise exception 'Exact independent print refund review required';end if;
 end if;
 return new;
end $$;
create function book_sales.print_remedy_complete() returns trigger language plpgsql security definer set search_path='' as $$
declare p book_sales.print_remedy_proposal; cid uuid;
begin
 select * into p from book_sales.print_remedy_proposal where order_id=new.order_id and snapshot->>'provider'=new.provider and snapshot->>'charge'=new.charge;
 if p.id is not null then
  if p.snapshot->>'kind'='return' then
   cid:=gen_random_uuid();insert into book_sales.sale_credits values(cid,new.order_id,new.confirmed_at,(p.snapshot->>'net_credit')::bigint,'print-remedy:'||p.id);
  end if;
  insert into book_sales.print_remedy_receipt values(p.id,new.refund_id,cid);
  update book_sales.support_request set closed_at=new.confirmed_at,closure='refund_confirmed' where id=p.request_id;
 end if;
 return null;
end $$;
create function book_sales.print_credit_gate() returns trigger language plpgsql security definer set search_path='' as $$
declare p book_sales.print_remedy_proposal; f book_sales.refunds;
begin
 perform 1 from book_sales.orders where order_id=new.order_id for update;
 select * into p from book_sales.print_remedy_proposal where order_id=new.order_id;
 if p.id is not null then
  select * into f from book_sales.refunds where order_id=p.order_id and provider=p.snapshot->>'provider' and charge=p.snapshot->>'charge';
  if p.snapshot->>'kind'<>'return' or f.refund_id is null or new.approval_ref is distinct from 'print-remedy:'||p.id or new.item_net_centavos is distinct from (p.snapshot->>'net_credit')::bigint or new.effective_at is distinct from f.confirmed_at or not exists(select 1 from book_sales.print_remedy_review where proposal_id=p.id and approved) then raise exception 'Exact confirmed print refund credit required';end if;
 elsif exists(select 1 from book_sales.support_request r where r.order_id=new.order_id and book_sales.print_remedy_snapshot(r.id) is not null) then raise exception 'Print refund review required before credit';end if;
 return new;
end $$;
create trigger aa_print_remedy_gate before insert on book_sales.refunds for each row execute function book_sales.print_remedy_gate();
create trigger zz_print_remedy_complete after insert on book_sales.refunds for each row execute function book_sales.print_remedy_complete();
create trigger aa_print_credit_gate before insert on book_sales.sale_credits for each row execute function book_sales.print_credit_gate();
create function book_sales.print_remedy_status(p_request uuid,p_actor uuid) returns jsonb language plpgsql stable set search_path='' as $$
declare p book_sales.print_remedy_proposal; v book_sales.print_remedy_review; z book_sales.print_remedy_receipt; r book_sales.support_request; snap jsonb;
begin
 select * into strict r from book_sales.support_request where id=p_request;
 snap:=book_sales.print_remedy_snapshot(p_request);
 select * into p from book_sales.print_remedy_proposal where request_id=p_request;
 select * into v from book_sales.print_remedy_review where proposal_id=p.id;
 select * into z from book_sales.print_remedy_receipt where proposal_id=p.id;
 return jsonb_build_object('proposal_id',p.id,'amount',coalesce(p.snapshot,snap)->>'amount','net_credit',coalesce(p.snapshot,snap)->>'net_credit','inspection_ref',coalesce(p.snapshot,snap)->>'inspection_ref','refund_id',z.refund_id,'credit_id',z.credit_id,'proposal_evidence',p.evidence_ref,'review_evidence',v.evidence_ref,'status',case when z.refund_id is not null then 'confirmed' when v.approved=false then 'declined' when p.id is not null and p.snapshot is distinct from snap then 'changed' when v.approved then 'approved' when p.id is not null then 'pending' when snap is not null then 'eligible' else 'not_eligible' end,
 'can_propose',p.id is null and snap is not null and commercial_work.allowed(p_actor,'payment'),
 'can_review',p.id is not null and v.proposal_id is null and p.proposer<>p_actor and commercial_work.allowed(p_actor,'finance'),
 'can_approve',coalesce(p.snapshot=snap and commercial_work.allowed(p.proposer,'payment'),false),
 'inspection_options',case when r.kind='return' and r.closed_at is null and commercial_work.allowed(p_actor,'acceptance') then (select coalesce(jsonb_agg(jsonb_build_object('id',d.event_id,'reference',d.evidence,'remaining',d.qty-coalesce((select sum(rt.received_units) from book_sales.returns rt where rt.delivery_id=d.event_id),0)) order by d.delivered_at,d.event_id),'[]') from book_sales.deliveries d join book_sales.shipments s on s.shipment_id=d.shipment_id where s.order_id=r.order_id) else '[]'::jsonb end);
end $$;
revoke all on function book_sales.print_remedy_snapshot(uuid),book_sales.print_remedy_gate(),book_sales.print_remedy_complete(),book_sales.print_credit_gate(),book_sales.print_remedy_status(uuid,uuid) from public,anon,authenticated,service_role;
revoke all on function public.book_propose_print_remedy(uuid,text),public.book_review_print_remedy(uuid,boolean,text),public.book_inspect_print_return(uuid,uuid,uuid,timestamptz,integer,integer,text) from public,anon,authenticated,service_role;
grant execute on function public.book_propose_print_remedy(uuid,text),public.book_review_print_remedy(uuid,boolean,text),public.book_inspect_print_return(uuid,uuid,uuid,timestamptz,integer,integer,text) to authenticated;
CREATE OR REPLACE FUNCTION book_sales.support_rows(p_owner uuid, p_order uuid, p_view text, p_page integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc,x.id),'[]') from (
 select r.id,r.order_id,r.kind,r.detail,r.created_at,r.closed_at,r.closure,v.title,v.volume_number,e.format,o.status,
 case when e.format='digital' then o.unlocked_at is not null and o.access_revoked_at is null and book_sales.ready(e) end as catalog_ready,
 coalesce((select jsonb_agg(jsonb_build_object('message',z.message,'at',z.created_at) order by z.created_at,z.id) from (select * from book_sales.support_reply t where t.request_id=r.id order by t.created_at desc,t.id desc limit 20) z),'[]') replies,
 (select count(*) from book_sales.support_reply z where z.request_id=r.id) reply_count,
 case when p_owner is null and e.format='print' and r.kind in ('cancel','return') then book_sales.print_remedy_status(r.id,auth.uid()) end as print_review
 from book_sales.support_request r join book_sales.orders o on o.order_id=r.order_id join book_sales.editions e on e.edition_id=o.edition_id join book_sales.volumes v on v.volume_id=e.volume_id
 where (p_owner is null or o.reader_id=p_owner) and (p_order is null or o.order_id=p_order)
 and (p_view='all' or (p_view='open' and r.closed_at is null) or (p_view='history' and r.closed_at is not null))
 order by r.created_at desc,r.id limit 26 offset ((p_page-1)::bigint*25)
 ) x
$function$;
CREATE OR REPLACE FUNCTION public.book_close_support(p_request uuid, p_closure text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare actor uuid:=book_sales.verified_reader(); q book_sales.support_request;
begin
 if p_closure is null or p_closure not in ('reader_confirmed','withdrawn') then raise exception 'Invalid closure';end if;
 perform 1 from book_sales.orders o join book_sales.support_request r on r.order_id=o.order_id where r.id=p_request and o.reader_id=actor for update of o;
 select r.* into strict q from book_sales.support_request r join book_sales.orders o on o.order_id=r.order_id where r.id=p_request and o.reader_id=actor for update of r;
 if q.closed_at is not null then if q.closure=p_closure then return;else raise exception 'Request closed';end if;end if;
 if exists(select 1 from book_sales.print_remedy_proposal p left join book_sales.print_remedy_review v on v.proposal_id=p.id where p.request_id=q.id and (v.approved is null or v.approved)) then raise exception 'Refund review in progress';end if;
 if p_closure='reader_confirmed' and not exists(select 1 from book_sales.support_reply where request_id=q.id) then raise exception 'No support response';end if;
 update book_sales.support_request set closed_at=clock_timestamp(),closure=p_closure where id=q.id;
end $function$;
CREATE OR REPLACE FUNCTION public.book_request_support(p_order uuid, p_kind text, p_detail text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare actor uuid:=book_sales.verified_reader(); o book_sales.orders; fmt text; saved uuid;
begin
 if p_kind is null or p_kind not in ('digital_access','payment','delivery','return','cancel') or p_detail is null or length(btrim(p_detail)) not between 1 and 500 then raise exception 'Invalid request';end if;
 select * into strict o from book_sales.orders where order_id=p_order and reader_id=actor for update;
 select e.format into strict fmt from book_sales.editions e where e.edition_id=o.edition_id;
 if (p_kind<>'payment' and not exists(select 1 from book_sales.payments p where p.order_id=o.order_id)) or (p_kind='digital_access' and (fmt<>'digital' or o.unlocked_at is null or o.access_revoked_at is not null)) or (p_kind in ('delivery','return') and (fmt<>'print' or o.status not in ('paid','dispatched','delivered','refunded'))) then raise exception 'Request does not match purchase';end if;
 if p_kind='cancel' and (fmt<>'print' or o.status<>'paid' or exists(select 1 from book_sales.shipments where order_id=o.order_id)) then raise exception 'Unshipped paid print order required';end if;
 insert into book_sales.support_request(order_id,kind,detail) values(o.order_id,p_kind,btrim(p_detail)) on conflict(order_id,kind) where closed_at is null do nothing returning id into saved;
 if saved is null then select id into strict saved from book_sales.support_request where order_id=o.order_id and kind=p_kind and closed_at is null and detail=btrim(p_detail);end if;
 return saved;
end $function$;
CREATE OR REPLACE FUNCTION public.book_my_support(p_order uuid DEFAULT NULL::uuid, p_page integer DEFAULT 1)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare actor uuid:=book_sales.verified_reader(); summary jsonb;
begin
 if p_page is null or p_page not between 1 and 100000 then raise exception 'Invalid page';end if;
 if p_order is not null then
 select jsonb_build_object('order_id',o.order_id,'title',v.title,'volume_number',v.volume_number,'format',e.format,'status',o.status,
 'has_payment',exists(select 1 from book_sales.payments p where p.order_id=o.order_id),
 'can_report_access',e.format='digital' and o.unlocked_at is not null and o.access_revoked_at is null,
 'can_cancel',e.format='print' and o.status='paid' and not exists(select 1 from book_sales.shipments s where s.order_id=o.order_id),
 'can_report_delivery',e.format='print' and o.status in ('paid','dispatched','delivered','refunded'))
 into strict summary from book_sales.orders o join book_sales.editions e on e.edition_id=o.edition_id join book_sales.volumes v on v.volume_id=e.volume_id where o.reader_id=actor and o.order_id=p_order;
 end if;
 return jsonb_build_object('order',summary,'rows',book_sales.support_rows(actor,p_order,'all',p_page));
end $function$;
CREATE OR REPLACE FUNCTION book_sales.ship(p_event uuid, p_order uuid, p_lot uuid, p_qty integer, p_at timestamp with time zone, p_ref text)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare o book_sales.orders; past book_sales.shipments; available integer;
begin
 select * into strict o from book_sales.orders where order_id=p_order for update;
 select * into past from book_sales.shipments where shipment_id=p_event;
 if found then return (past.order_id,past.lot_id,past.qty,past.shipped_at,past.carrier_ref) is not distinct from (p_order,p_lot,p_qty,p_at,p_ref); end if;
 if exists(select 1 from book_sales.print_remedy_proposal p left join book_sales.print_remedy_review v on v.proposal_id=p.id where p.order_id=p_order and p.snapshot->>'kind'='cancel' and (v.approved is null or v.approved)) then return false;end if;
 select a.qty-coalesce((select sum(s.qty) from book_sales.shipments s where s.order_id=a.order_id and s.lot_id=a.lot_id),0)
 into available from book_sales.allocations a join book_sales.stock_lots l using(lot_id) where a.order_id=p_order and a.lot_id=p_lot and l.quarantine_at is null for share of l;
 if available is null or p_qty not between 1 and available or o.status not in ('paid','dispatched') or p_at>now() or not exists(select 1 from book_sales.payments where order_id=p_order and outcome='committed' and confirmed_at<=p_at) then return false; end if;
 insert into book_sales.shipments values(p_event,p_order,p_lot,p_qty,p_at,p_ref);
 update book_sales.orders set status='dispatched' where order_id=p_order;return true;
end $function$;
