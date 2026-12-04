-- Slice 10E: owned purchase support and narrow duplicate-charge review.
create table book_sales.support_request(
 id uuid primary key default gen_random_uuid(), order_id uuid not null references book_sales.orders(order_id),
 kind text not null check(kind in ('digital_access','payment','delivery','return')),
 detail text not null check(length(btrim(detail)) between 1 and 500),
 created_at timestamptz not null default clock_timestamp(),
 closed_at timestamptz, closure text check(closure in ('reader_confirmed','withdrawn')),
 check((closed_at is null)=(closure is null))
);
create unique index book_support_one_open on book_sales.support_request(order_id,kind) where closed_at is null;
create table book_sales.support_reply(
 id uuid primary key default gen_random_uuid(), request_id uuid not null references book_sales.support_request(id),
 actor uuid not null references auth.users(id), message text not null check(length(btrim(message)) between 1 and 500),
 created_at timestamptz not null default clock_timestamp()
);
create table book_sales.duplicate_refund_proposal(
 id uuid primary key, order_id uuid not null references book_sales.orders(order_id), provider text not null, charge text not null,
 amount bigint not null check(amount between 1 and 200000), proposer uuid not null references auth.users(id),
 evidence_ref text not null check(length(btrim(evidence_ref)) between 1 and 200), created_at timestamptz not null default clock_timestamp(),
 unique(provider,charge), foreign key(provider,charge) references book_sales.payments(provider,charge)
);
create table book_sales.duplicate_refund_review(
 proposal_id uuid primary key references book_sales.duplicate_refund_proposal(id), reviewer uuid not null references auth.users(id),
 approved boolean not null, evidence_ref text not null check(length(btrim(evidence_ref)) between 1 and 200), reviewed_at timestamptz not null default clock_timestamp()
);
create table book_sales.duplicate_refund_receipt(
 proposal_id uuid primary key references book_sales.duplicate_refund_proposal(id),
 refund_id uuid not null unique references book_sales.refunds(refund_id)
);
alter table book_sales.support_request enable row level security;
alter table book_sales.support_reply enable row level security;
alter table book_sales.duplicate_refund_proposal enable row level security;
alter table book_sales.duplicate_refund_review enable row level security;
alter table book_sales.duplicate_refund_receipt enable row level security;
revoke all on book_sales.support_request,book_sales.support_reply,book_sales.duplicate_refund_proposal,book_sales.duplicate_refund_review,book_sales.duplicate_refund_receipt from public,anon,authenticated,service_role;

create function book_sales.verified_reader()
returns uuid language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=auth.uid();
begin
 if actor is null or not book_sales.reader(actor) or not exists(select 1 from auth.users u where u.id=actor and u.email_confirmed_at is not null) then raise insufficient_privilege;end if;
 return actor;
end $$;
revoke all on function book_sales.verified_reader() from public,anon,authenticated,service_role;
create function public.book_request_support(p_order uuid,p_kind text,p_detail text)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=book_sales.verified_reader(); o book_sales.orders; fmt text; saved uuid;
begin
 if p_kind is null or p_kind not in ('digital_access','payment','delivery','return') or p_detail is null or length(btrim(p_detail)) not between 1 and 500 then raise exception 'Invalid request';end if;
 select * into strict o from book_sales.orders where order_id=p_order and reader_id=actor for update;
 select e.format into strict fmt from book_sales.editions e where e.edition_id=o.edition_id;
 if (p_kind<>'payment' and not exists(select 1 from book_sales.payments p where p.order_id=o.order_id)) or (p_kind='digital_access' and (fmt<>'digital' or o.unlocked_at is null or o.access_revoked_at is not null)) or (p_kind in ('delivery','return') and (fmt<>'print' or o.status not in ('paid','dispatched','delivered','refunded'))) then raise exception 'Request does not match purchase';end if;
 insert into book_sales.support_request(order_id,kind,detail) values(o.order_id,p_kind,btrim(p_detail)) on conflict(order_id,kind) where closed_at is null do nothing returning id into saved;
 if saved is null then select id into strict saved from book_sales.support_request where order_id=o.order_id and kind=p_kind and closed_at is null and detail=btrim(p_detail);end if;
 return saved;
end $$;
create function public.book_reply_support(p_request uuid,p_message text)
returns void language plpgsql security definer set search_path='' as $$
declare actor uuid:=commercial_work.admin(); q book_sales.support_request;
begin
 if p_message is null or length(btrim(p_message)) not between 1 and 500 then raise exception 'Invalid reply';end if;
 select * into strict q from book_sales.support_request where id=p_request for update;
 if q.closed_at is not null then raise exception 'Request closed';end if;
 insert into book_sales.support_reply(request_id,actor,message) values(q.id,actor,btrim(p_message));
end $$;
create function public.book_close_support(p_request uuid,p_closure text)
returns void language plpgsql security definer set search_path='' as $$
declare actor uuid:=book_sales.verified_reader(); q book_sales.support_request;
begin
 if p_closure is null or p_closure not in ('reader_confirmed','withdrawn') then raise exception 'Invalid closure';end if;
 select r.* into strict q from book_sales.support_request r join book_sales.orders o on o.order_id=r.order_id where r.id=p_request and o.reader_id=actor for update of r;
 if q.closed_at is not null then if q.closure=p_closure then return;else raise exception 'Request closed';end if;end if;
 if p_closure='reader_confirmed' and not exists(select 1 from book_sales.support_reply where request_id=q.id) then raise exception 'No support response';end if;
 update book_sales.support_request set closed_at=clock_timestamp(),closure=p_closure where id=q.id;
end $$;
create function book_sales.support_rows(p_owner uuid,p_order uuid,p_view text,p_page integer)
returns jsonb language sql stable set search_path='' as $$
 select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc,x.id),'[]') from (
 select r.id,r.order_id,r.kind,r.detail,r.created_at,r.closed_at,r.closure,v.title,v.volume_number,e.format,o.status,
 case when e.format='digital' then o.unlocked_at is not null and o.access_revoked_at is null and book_sales.ready(e) end as catalog_ready,
 coalesce((select jsonb_agg(jsonb_build_object('message',z.message,'at',z.created_at) order by z.created_at,z.id) from (select * from book_sales.support_reply t where t.request_id=r.id order by t.created_at desc,t.id desc limit 20) z),'[]') replies,
 (select count(*) from book_sales.support_reply z where z.request_id=r.id) reply_count
 from book_sales.support_request r join book_sales.orders o on o.order_id=r.order_id join book_sales.editions e on e.edition_id=o.edition_id join book_sales.volumes v on v.volume_id=e.volume_id
 where (p_owner is null or o.reader_id=p_owner) and (p_order is null or o.order_id=p_order)
 and (p_view='all' or (p_view='open' and r.closed_at is null) or (p_view='history' and r.closed_at is not null))
 order by r.created_at desc,r.id limit 26 offset ((p_page-1)::bigint*25)
 ) x
$$;
revoke all on function book_sales.support_rows(uuid,uuid,text,integer) from public,anon,authenticated,service_role;
create function public.book_my_support(p_order uuid default null,p_page integer default 1)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=book_sales.verified_reader(); summary jsonb;
begin
 if p_page is null or p_page not between 1 and 100000 then raise exception 'Invalid page';end if;
 if p_order is not null then
 select jsonb_build_object('order_id',o.order_id,'title',v.title,'volume_number',v.volume_number,'format',e.format,'status',o.status,
 'has_payment',exists(select 1 from book_sales.payments p where p.order_id=o.order_id),
 'can_report_access',e.format='digital' and o.unlocked_at is not null and o.access_revoked_at is null,
 'can_report_delivery',e.format='print' and o.status in ('paid','dispatched','delivered','refunded'))
 into strict summary from book_sales.orders o join book_sales.editions e on e.edition_id=o.edition_id join book_sales.volumes v on v.volume_id=e.volume_id where o.reader_id=actor and o.order_id=p_order;
 end if;
 return jsonb_build_object('order',summary,'rows',book_sales.support_rows(actor,p_order,'all',p_page));
end $$;

create function book_sales.routine_duplicate_amount(p_order uuid,p_provider text,p_charge text)
returns bigint language sql stable set search_path='' as $$
 select p.amount from book_sales.payments p join book_sales.orders o on o.order_id=p.order_id
 where p.order_id=p_order and p.provider=p_provider and p.charge=p_charge and p.outcome='refund_due' and p.currency='PHP'
 and p.amount=o.amount_centavos and p.amount between 1 and 200000
 and o.status in ('unlocked','paid','dispatched','delivered') and (select count(*) from book_sales.payments x where x.order_id=o.order_id)=2
 and exists(select 1 from book_sales.payments x where x.order_id=o.order_id and x.provider=p.provider and x.charge<>p.charge and x.outcome in ('fulfilled','committed') and x.currency=p.currency and x.amount=p.amount)
 and not exists(select 1 from book_sales.refunds r where r.order_id=o.order_id)
$$;
revoke all on function book_sales.routine_duplicate_amount(uuid,text,text) from public,anon,authenticated,service_role;
create function public.book_propose_duplicate_refund(p_id uuid,p_order uuid,p_provider text,p_charge text,p_evidence text)
returns void language plpgsql security definer set search_path='' as $$
declare actor uuid:=commercial_work.admin(); amount_value bigint;
begin
 if not commercial_work.allowed(actor,'payment') then raise insufficient_privilege;end if;
 if p_id is null or p_evidence is null or length(btrim(p_evidence)) not between 1 and 200 then raise exception 'Evidence required';end if;
 perform 1 from book_sales.orders where order_id=p_order for update;
 amount_value:=book_sales.routine_duplicate_amount(p_order,p_provider,p_charge);
 if amount_value is null then raise exception 'Not an eligible routine duplicate';end if;
 insert into book_sales.duplicate_refund_proposal(id,order_id,provider,charge,amount,proposer,evidence_ref) values(p_id,p_order,p_provider,p_charge,amount_value,actor,btrim(p_evidence));
end $$;
create function public.book_review_duplicate_refund(p_id uuid,p_approved boolean,p_evidence text)
returns void language plpgsql security definer set search_path='' as $$
declare actor uuid:=commercial_work.admin(); d book_sales.duplicate_refund_proposal;
begin
 if not commercial_work.allowed(actor,'finance') then raise insufficient_privilege;end if;
 if p_approved is null or p_evidence is null or length(btrim(p_evidence)) not between 1 and 200 then raise exception 'Evidence required';end if;
 select * into strict d from book_sales.duplicate_refund_proposal where id=p_id;
 perform 1 from book_sales.orders where order_id=d.order_id for update;
 select * into strict d from book_sales.duplicate_refund_proposal where id=p_id for update;
 if d.proposer=actor or (p_approved and (not commercial_work.allowed(d.proposer,'payment') or book_sales.routine_duplicate_amount(d.order_id,d.provider,d.charge) is distinct from d.amount)) then raise exception 'Independent current finance review required';end if;
 insert into book_sales.duplicate_refund_review(proposal_id,reviewer,approved,evidence_ref) values(p_id,actor,p_approved,btrim(p_evidence));
end $$;
-- Protect the actual cash ledger, even when a trusted operator uses the original private writer.
create function book_sales.routine_duplicate_gate()
returns trigger language plpgsql security definer set search_path='' as $$
declare d book_sales.duplicate_refund_proposal; v book_sales.duplicate_refund_review; amt bigint;
begin
 perform 1 from book_sales.orders where order_id=new.order_id for update;
 amt:=book_sales.routine_duplicate_amount(new.order_id,new.provider,new.charge);
 select * into d from book_sales.duplicate_refund_proposal where provider=new.provider and charge=new.charge;
 if d.id is not null or amt is not null then
 select * into v from book_sales.duplicate_refund_review where proposal_id=d.id;
 if d.id is null or v.approved is distinct from true or amt is distinct from d.amount or d.order_id<>new.order_id or new.amount_centavos<>d.amount or new.confirmed_at<v.reviewed_at or length(btrim(coalesce(new.provider_ref,''))) not between 1 and 200 or length(btrim(coalesce(new.evidence,''))) not between 1 and 500 then raise exception 'Exact independently reviewed duplicate refund required';end if;
 end if;
 return new;
end $$;
revoke all on function book_sales.routine_duplicate_gate() from public,anon,authenticated,service_role;
create trigger routine_duplicate_gate before insert on book_sales.refunds for each row execute function book_sales.routine_duplicate_gate();
create function book_sales.link_duplicate_receipt()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into book_sales.duplicate_refund_receipt(proposal_id,refund_id)
 select d.id,new.refund_id from book_sales.duplicate_refund_proposal d where d.provider=new.provider and d.charge=new.charge;
 return null;
end $$;
revoke all on function book_sales.link_duplicate_receipt() from public,anon,authenticated,service_role;
create trigger link_duplicate_receipt after insert on book_sales.refunds for each row execute function book_sales.link_duplicate_receipt();

create function public.book_support_workspace(p_view text default 'open',p_page integer default 1)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=commercial_work.admin(); result jsonb; summary jsonb;
begin
 if p_view is null or p_view not in ('open','history','payments') or p_page is null or p_page not between 1 and 100000 then raise exception 'Invalid support filters';end if;
 select jsonb_build_object('open',(select count(*) from book_sales.support_request where closed_at is null),'history',(select count(*) from book_sales.support_request where closed_at is not null),'payments',(select count(*) from book_sales.payments where outcome in ('refund_due','mismatch'))) into summary;
 if p_view<>'payments' then return jsonb_build_object('summary',summary,'rows',book_sales.support_rows(null,null,p_view,p_page));end if;
 with source as (
 select p.order_id,p.provider,p.charge,p.outcome,p.amount::text amount,p.currency,p.confirmed_at,p.evidence,v.title,v.volume_number,e.format,o.status,
 (select coalesce(sum(r.amount_centavos),0)::text from book_sales.refunds r where r.provider=p.provider and r.charge=p.charge) refunded,
 d.id proposal_id,d.evidence_ref proposal_evidence,rv.evidence_ref review_evidence,rv.reviewed_at,rr.refund_id,
 case when rr.refund_id is not null then 'confirmed' when rv.approved=false then 'declined' when d.id is not null and a.amount is null then 'changed' when rv.approved then 'approved' when d.id is not null then 'pending' when a.amount is not null then 'eligible' else 'not_eligible' end routine_status,
 d.id is null and a.amount is not null and commercial_work.allowed(actor,'payment') can_propose,
 d.id is not null and rv.proposal_id is null and d.proposer<>actor and commercial_work.allowed(actor,'finance') can_review,
 coalesce(a.amount=d.amount and commercial_work.allowed(d.proposer,'payment'),false) can_approve
 from book_sales.payments p join book_sales.orders o on o.order_id=p.order_id join book_sales.editions e on e.edition_id=o.edition_id join book_sales.volumes v on v.volume_id=e.volume_id
 left join book_sales.duplicate_refund_proposal d on d.provider=p.provider and d.charge=p.charge left join book_sales.duplicate_refund_review rv on rv.proposal_id=d.id left join book_sales.duplicate_refund_receipt rr on rr.proposal_id=d.id
 cross join lateral (select book_sales.routine_duplicate_amount(p.order_id,p.provider,p.charge) amount) a
 where p.outcome in ('refund_due','mismatch') order by p.confirmed_at desc,p.provider,p.charge limit 26 offset ((p_page-1)::bigint*25)
 )
 select jsonb_build_object('summary',summary,'rows',coalesce(jsonb_agg(to_jsonb(x) order by x.confirmed_at desc,x.provider,x.charge),'[]')) into result from source x;
 return result;
end $$;
revoke all on function public.book_request_support(uuid,text,text),public.book_reply_support(uuid,text),public.book_close_support(uuid,text),public.book_my_support(uuid,integer),public.book_propose_duplicate_refund(uuid,uuid,text,text,text),public.book_review_duplicate_refund(uuid,boolean,text),public.book_support_workspace(text,integer) from public,anon,authenticated,service_role;
grant execute on function public.book_request_support(uuid,text,text),public.book_reply_support(uuid,text),public.book_close_support(uuid,text),public.book_my_support(uuid,integer),public.book_propose_duplicate_refund(uuid,uuid,text,text,text),public.book_review_duplicate_refund(uuid,boolean,text),public.book_support_workspace(text,integer) to authenticated;

-- Compare external confirmation against actual wall time, not transaction start.
CREATE OR REPLACE FUNCTION book_sales.check_adjustment()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare o book_sales.orders; p book_sales.payments;
begin
 select * into strict o from book_sales.orders where order_id=new.order_id for update;
 if tg_table_name='sale_credits' then
  if new.effective_at>now() or new.item_net_centavos+(select coalesce(sum(item_net_centavos),0) from book_sales.sale_credits where order_id=o.order_id)>
    (select coalesce(sum(item_net_centavos),0) from book_sales.earned_lines where order_id=o.order_id and earned_at<=new.effective_at)
    then raise exception 'Credit exceeds eligible sales';end if;
 else
  select * into strict p from book_sales.payments where order_id=o.order_id and provider=new.provider and charge=new.charge;
  if new.confirmed_at not between p.confirmed_at and clock_timestamp() or new.amount_centavos+(select coalesce(sum(amount_centavos),0) from book_sales.refunds where provider=new.provider and charge=new.charge)>p.amount then raise exception 'Invalid refund evidence';end if;
  if new.amount_centavos+(select coalesce(sum(amount_centavos),0) from book_sales.refunds where provider=new.provider and charge=new.charge)=p.amount then
    if p.outcome='fulfilled' then update book_sales.orders set access_revoked_at=new.confirmed_at,status='refunded' where order_id=new.order_id;
    elsif o.status='refund_due' and p.outcome='refund_due' then update book_sales.orders set status='refunded' where order_id=new.order_id;
    end if;
  end if;
 end if;
 return new;
end $function$;
