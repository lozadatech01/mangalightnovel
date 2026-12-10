-- Slice 10F: full original digital access remedy with exact earned-sale credit.
create table book_sales.digital_remedy_proposal(
 id uuid primary key default gen_random_uuid(), order_id uuid not null unique references book_sales.orders(order_id),
 snapshot jsonb not null, proposer uuid not null references auth.users(id), evidence_ref text not null check(length(btrim(evidence_ref)) between 1 and 200),
 created_at timestamptz not null default clock_timestamp()
);
create table book_sales.digital_remedy_review(
 proposal_id uuid primary key references book_sales.digital_remedy_proposal(id), reviewer uuid not null references auth.users(id),
 approved boolean not null, rights_ref text not null check(length(btrim(rights_ref)) between 1 and 200),
 finance_ref text not null check(length(btrim(finance_ref)) between 1 and 200), reviewed_at timestamptz not null default clock_timestamp()
);
create table book_sales.digital_remedy_receipt(
 proposal_id uuid primary key references book_sales.digital_remedy_proposal(id),
 refund_id uuid not null unique references book_sales.refunds(refund_id), credit_id uuid not null unique references book_sales.sale_credits(credit_id)
);
alter table book_sales.digital_remedy_proposal enable row level security;
alter table book_sales.digital_remedy_review enable row level security;
alter table book_sales.digital_remedy_receipt enable row level security;
revoke all on book_sales.digital_remedy_proposal,book_sales.digital_remedy_review,book_sales.digital_remedy_receipt from public,anon,authenticated,service_role;

create function book_sales.digital_remedy_snapshot(p_order uuid)
returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('order',o.order_id,'edition',e.edition_id,'current_revision',e.offer_revision,'current_rights',e.rights_ref,'original_rights',o.rights_ref,
 'terms',o.terms_ref,'provider',p.provider,'charge',p.charge,'amount',p.amount::text,'net',o.item_net::text)
 from book_sales.orders o join book_sales.editions e on e.edition_id=o.edition_id join book_sales.payments p on p.order_id=o.order_id
 where o.order_id=p_order and e.format='digital' and not e.continued_access and o.status='unlocked' and o.unlocked_at is not null and o.access_revoked_at is null
 and o.qty=1 and o.shipping=0 and o.item_net>0 and p.outcome='fulfilled' and p.currency='PHP' and p.amount=o.amount_centavos and p.amount=o.item_net::bigint+o.unit_tax and p.amount between 1 and 200000
 and (select count(*) from book_sales.payments x where x.order_id=o.order_id)=1
 and not exists(select 1 from book_sales.refunds r where r.order_id=o.order_id)
 and not exists(select 1 from book_sales.sale_credits c where c.order_id=o.order_id)
$$;
revoke all on function book_sales.digital_remedy_snapshot(uuid) from public,anon,authenticated,service_role;

create function public.book_propose_digital_remedy(p_order uuid,p_evidence text)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=commercial_work.admin(); snapshot_value jsonb; saved uuid;
begin
 if not commercial_work.allowed(actor,'payment') then raise insufficient_privilege;end if;
 if p_evidence is null or length(btrim(p_evidence)) not between 1 and 200 then raise exception 'Evidence required';end if;
 perform 1 from book_sales.editions e join book_sales.orders o on o.edition_id=e.edition_id where o.order_id=p_order for update of e;
 perform 1 from book_sales.orders where order_id=p_order for update;
 snapshot_value:=book_sales.digital_remedy_snapshot(p_order);
 if snapshot_value is null then raise exception 'No exact routine unavailable-access remedy';end if;
 insert into book_sales.digital_remedy_proposal(order_id,snapshot,proposer,evidence_ref) values(p_order,snapshot_value,actor,btrim(p_evidence)) returning id into saved;
 return saved;
end $$;
create function public.book_review_digital_remedy(p_proposal uuid,p_approved boolean,p_rights text,p_finance text)
returns void language plpgsql security definer set search_path='' as $$
declare actor uuid:=commercial_work.admin(); d book_sales.digital_remedy_proposal;
begin
 if not commercial_work.allowed(actor,'rights') or not commercial_work.allowed(actor,'finance') then raise insufficient_privilege;end if;
 if p_approved is null or p_rights is null or p_finance is null or length(btrim(p_rights)) not between 1 and 200 or length(btrim(p_finance)) not between 1 and 200 then raise exception 'Independent rights and finance evidence required';end if;
 select * into strict d from book_sales.digital_remedy_proposal where id=p_proposal;
 perform 1 from book_sales.editions e join book_sales.orders o on o.edition_id=e.edition_id where o.order_id=d.order_id for update of e;
 perform 1 from book_sales.orders where order_id=d.order_id for update;
 select * into strict d from book_sales.digital_remedy_proposal where id=p_proposal for update;
 if d.proposer=actor or (p_approved and (not commercial_work.allowed(d.proposer,'payment') or book_sales.digital_remedy_snapshot(d.order_id) is distinct from d.snapshot)) then raise exception 'Independent current rights and finance review required';end if;
 insert into book_sales.digital_remedy_review(proposal_id,reviewer,approved,rights_ref,finance_ref) values(p_proposal,actor,p_approved,btrim(p_rights),btrim(p_finance));
end $$;
revoke all on function public.book_propose_digital_remedy(uuid,text),public.book_review_digital_remedy(uuid,boolean,text,text) from public,anon,authenticated,service_role;
grant execute on function public.book_propose_digital_remedy(uuid,text),public.book_review_digital_remedy(uuid,boolean,text,text) to authenticated;

-- This trigger name sorts before book_refund_check, which revokes fulfilled access.
-- Bind only the exact original full digital charge; unrelated exceptional paths remain operator-mediated.
create function book_sales.digital_remedy_gate()
returns trigger language plpgsql security definer set search_path='' as $$
declare d book_sales.digital_remedy_proposal; v book_sales.digital_remedy_review; snapshot_value jsonb;
begin
 if not exists(select 1 from book_sales.orders o join book_sales.editions e on e.edition_id=o.edition_id where o.order_id=new.order_id and e.format='digital') then return new;end if;
 perform 1 from book_sales.editions e join book_sales.orders o on o.edition_id=e.edition_id where o.order_id=new.order_id for update of e;
 perform 1 from book_sales.orders where order_id=new.order_id for update;
 snapshot_value:=book_sales.digital_remedy_snapshot(new.order_id);
 select * into d from book_sales.digital_remedy_proposal where order_id=new.order_id;
 if d.id is not null or snapshot_value is not null then
  select * into v from book_sales.digital_remedy_review where proposal_id=d.id;
  if d.id is null or v.approved is distinct from true or snapshot_value is distinct from d.snapshot
   or new.provider is distinct from d.snapshot->>'provider' or new.charge is distinct from d.snapshot->>'charge'
   or new.amount_centavos is distinct from (d.snapshot->>'amount')::bigint or new.confirmed_at is null or new.confirmed_at<v.reviewed_at or new.confirmed_at>clock_timestamp()
   or length(btrim(coalesce(new.provider_ref,''))) not between 1 and 200 or length(btrim(coalesce(new.evidence,''))) not between 1 and 500 then raise exception 'Exact independently approved unavailable-access refund required';end if;
 end if;
 return new;
end $$;
revoke all on function book_sales.digital_remedy_gate() from public,anon,authenticated,service_role;
create trigger access_remedy_gate before insert on book_sales.refunds for each row execute function book_sales.digital_remedy_gate();

-- Existing cash refund, entitlement revocation and earned sale correction commit together.
create function book_sales.digital_remedy_credit()
returns trigger language plpgsql security definer set search_path='' as $$
declare d book_sales.digital_remedy_proposal; credit uuid;
begin
 select * into d from book_sales.digital_remedy_proposal where order_id=new.order_id;
 if d.id is null then return null;end if;
 if new.provider is distinct from d.snapshot->>'provider' or new.charge is distinct from d.snapshot->>'charge' or not exists(select 1 from book_sales.orders o where o.order_id=new.order_id and o.status='refunded' and o.access_revoked_at=new.confirmed_at) then raise exception 'Exact original refund and entitlement revocation required';end if;
 credit:=gen_random_uuid();
 insert into book_sales.sale_credits(credit_id,order_id,effective_at,item_net_centavos,approval_ref) values(credit,new.order_id,new.confirmed_at,(d.snapshot->>'net')::bigint,'digital-access-refund:'||d.id::text);
 insert into book_sales.digital_remedy_receipt values(d.id,new.refund_id,credit);
 return null;
end $$;
revoke all on function book_sales.digital_remedy_credit() from public,anon,authenticated,service_role;
create trigger access_remedy_credit after insert on book_sales.refunds for each row execute function book_sales.digital_remedy_credit();

CREATE OR REPLACE FUNCTION book_sales.check_adjustment()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare o book_sales.orders; p book_sales.payments;
begin
 select * into strict o from book_sales.orders where order_id=new.order_id for update;
 if tg_table_name='sale_credits' then
  if new.effective_at>clock_timestamp() or new.item_net_centavos+(select coalesce(sum(item_net_centavos),0) from book_sales.sale_credits where order_id=o.order_id)>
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
CREATE OR REPLACE FUNCTION public.book_orders(p_actor uuid, p_page integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select coalesce(jsonb_agg(to_jsonb(receipt) order by created_at desc,order_id),'[]'::jsonb) from (
 select o.order_id,v.title,v.volume_number,e.format,o.qty,o.amount_centavos,(e.format='digital' and o.unlocked_at is not null and o.access_revoked_at is null and not e.continued_access) as access_unavailable,o.created_at,o.item_net,o.unit_tax,o.shipping,o.expires_at,
 exists(select 1 from book_sales.payments p where p.order_id=o.order_id and p.outcome in ('refund_due','mismatch')
  and p.amount>coalesce((select sum(f.amount_centavos) from book_sales.refunds f where f.provider=p.provider and f.charge=p.charge),0)) as payment_issue,
 (select coalesce(sum(f.amount_centavos),0) from book_sales.refunds f where f.order_id=o.order_id) refunded_centavos,
 case when o.status='pending' and o.expires_at<=now() then 'expired' else o.status end as status,
 case when o.unlocked_at is not null and o.access_revoked_at is null and e.continued_access then
 (select jsonb_agg(jsonb_build_object('id',c.listing_id,'position',c.position) order by c.position) from book_sales.edition_chapters c join customer_catalog.listings l on l.id=c.listing_id where c.edition_id=o.edition_id and (l.withdrawn_at is null or l.withdrawn_at>now())) end as chapters
 from book_sales.orders o join book_sales.editions e using(edition_id) join book_sales.volumes v using(volume_id)
 where o.reader_id=p_actor and book_sales.reader(p_actor)
 order by o.created_at desc,o.order_id limit 25 offset ((greatest(1,least(p_page,100000))-1)*24)) receipt
$function$;

create function public.book_digital_remedy_workspace(p_view text default 'open',p_page integer default 1)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=commercial_work.admin(); result jsonb;
begin
 if p_view is null or p_view not in ('open','history') or p_page is null or p_page not between 1 and 100000 then raise exception 'Invalid filters';end if;
 with source as (
 select o.order_id,v.title,v.volume_number,e.edition_id,e.offer_revision,e.rights_ref current_rights,o.rights_ref original_rights,o.terms_ref,
 o.amount_centavos::text amount,o.item_net::text net,o.created_at,o.status,d.id proposal_id,d.snapshot,d.evidence_ref proposal_evidence,
 rv.rights_ref rights_evidence,rv.finance_ref finance_evidence,rv.reviewed_at,rr.refund_id,rr.credit_id,
 case when rr.refund_id is not null then 'confirmed' when rv.approved=false then 'declined' when d.id is not null and a.snapshot is distinct from d.snapshot then 'changed' when rv.approved then 'approved' when d.id is not null then 'pending' when a.snapshot is not null then 'eligible' else 'not_eligible' end as remedy_status,
 d.id is null and a.snapshot is not null and commercial_work.allowed(actor,'payment') can_propose,
 d.id is not null and rv.proposal_id is null and d.proposer<>actor and commercial_work.allowed(actor,'rights') and commercial_work.allowed(actor,'finance') can_review,
 coalesce(d.id is not null and a.snapshot=d.snapshot and commercial_work.allowed(d.proposer,'payment'),false) can_approve,
 coalesce(a.snapshot,d.snapshot)->>'provider' provider,coalesce(a.snapshot,d.snapshot)->>'charge' charge,
 (select count(*) from book_sales.support_request q where q.order_id=o.order_id and q.kind='digital_access' and q.closed_at is null) open_support
 from book_sales.orders o join book_sales.editions e on e.edition_id=o.edition_id join book_sales.volumes v on v.volume_id=e.volume_id
 left join book_sales.digital_remedy_proposal d on d.order_id=o.order_id left join book_sales.digital_remedy_review rv on rv.proposal_id=d.id left join book_sales.digital_remedy_receipt rr on rr.proposal_id=d.id
 cross join lateral (select book_sales.digital_remedy_snapshot(o.order_id) snapshot) a
 where e.format='digital' and ((not e.continued_access and o.unlocked_at is not null and o.access_revoked_at is null) or d.id is not null)
 ), counts as (select jsonb_build_object('open',count(*) filter(where remedy_status not in ('confirmed','declined')),'history',count(*) filter(where remedy_status in ('confirmed','declined'))) summary from source),
 page_rows as (select * from source where (p_view='open' and remedy_status not in ('confirmed','declined')) or (p_view='history' and remedy_status in ('confirmed','declined')) order by created_at desc,order_id limit 26 offset ((p_page-1)::bigint*25))
 select jsonb_build_object('summary',counts.summary,'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc,x.order_id),'[]') from page_rows x)) into result from counts;
 return result;
end $$;
revoke all on function public.book_digital_remedy_workspace(text,integer) from public,anon,authenticated,service_role;
grant execute on function public.book_digital_remedy_workspace(text,integer) to authenticated;
