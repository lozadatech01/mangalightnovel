create schema book_sales;
revoke all on schema book_sales from public, anon, authenticated, service_role;

create table book_sales.volumes (
 volume_id uuid primary key, work_id text not null references manga_analytics.dim_work, volume_number integer not null check(volume_number>0),
 title text not null check(length(trim(title)) between 1 and 180), unique(work_id,volume_number)
);
create table book_sales.editions (
 edition_id uuid primary key, volume_id uuid not null references book_sales.volumes, format text not null check(format in ('digital','print')),
 offer_revision integer not null check(offer_revision>0), supplier_key text not null check(trim(supplier_key)<>''),
 item_net integer not null check(item_net>0), unit_tax integer not null check(unit_tax>=0), shipping integer not null check(shipping>=0),
 terms_ref text not null check(trim(terms_ref)<>''), rights_ref text not null check(trim(rights_ref)<>''),
 holder_bps integer not null check(holder_bps between 0 and 10000), sale_from timestamptz not null, sale_until timestamptz not null check(sale_until>sale_from),
 paused_at timestamptz, continued_access boolean not null,
 check(format<>'digital' or shipping=0)
);
create table book_sales.edition_chapters (
 edition_id uuid not null references book_sales.editions, listing_id uuid not null unique references customer_catalog.listings,
 position integer not null check(position>0), primary key(edition_id,position)
);
create table book_sales.stock_lots (
 lot_id uuid primary key, edition_id uuid not null references book_sales.editions, location text not null check(trim(location)<>''), received_at timestamptz not null,
 accepted_units integer not null check(accepted_units>0), cost_centavos integer check(cost_centavos>=0),
 acceptance_ref text not null unique check(trim(acceptance_ref)<>''), quarantine_at timestamptz
);
create table book_sales.orders (
 order_id uuid primary key, reader_id uuid not null, edition_id uuid not null references book_sales.editions,
 offer_revision integer not null, qty integer not null check(qty between 1 and 99), item_net integer not null, unit_tax integer not null,
 shipping integer not null, holder_bps integer not null, terms_ref text not null, rights_ref text not null, supplier_key text not null,
 status text not null check(status in ('pending','expired','unlocked','paid','dispatched','delivered','refund_due','refunded')),
 amount_centavos bigint generated always as (qty*(item_net::bigint+unit_tax)+shipping) stored,
 created_at timestamptz not null default statement_timestamp(), expires_at timestamptz not null, destination jsonb,
 unlocked_at timestamptz, access_revoked_at timestamptz
);
create index on book_sales.orders(reader_id,created_at desc);
create table book_sales.allocations(
 order_id uuid references book_sales.orders,lot_id uuid references book_sales.stock_lots,qty integer not null check(qty>0),primary key(order_id,lot_id)
);
create index on book_sales.allocations(lot_id);
create table book_sales.payments(
 provider text not null, charge text not null,order_id uuid not null references book_sales.orders,
 amount bigint not null check(amount>0),currency text not null,confirmed_at timestamptz not null,evidence text not null check(trim(evidence)<>''),
 outcome text not null check(outcome in ('fulfilled','committed','refund_due','mismatch')), primary key(provider,charge)
);
create unique index on book_sales.payments(order_id) where outcome in ('fulfilled','committed');
create table book_sales.shipments(
 shipment_id uuid primary key,order_id uuid not null references book_sales.orders,lot_id uuid not null references book_sales.stock_lots,
 qty integer not null check(qty>0),shipped_at timestamptz not null,carrier_ref text not null check(trim(carrier_ref)<>''), unique(order_id,lot_id,carrier_ref)
);
create table book_sales.deliveries (
 event_id uuid primary key,shipment_id uuid not null references book_sales.shipments,qty integer not null check(qty>0),
 delivered_at timestamptz not null,evidence text not null check(trim(evidence)<>'')
);
create table book_sales.sale_credits(
 credit_id uuid primary key,order_id uuid not null references book_sales.orders,effective_at timestamptz not null,item_net_centavos bigint not null check(item_net_centavos>0),
 approval_ref text not null unique check(trim(approval_ref)<>'')
);
create table book_sales.refunds(
 refund_id uuid primary key, order_id uuid not null references book_sales.orders,provider text not null,charge text not null,
 provider_ref text not null,confirmed_at timestamptz not null,amount_centavos bigint not null check(amount_centavos>0),evidence text not null check(trim(evidence)<>''),
 foreign key(provider,charge) references book_sales.payments,unique(provider,provider_ref)
);
create view book_sales.earned_lines with(security_invoker=true) as
 select o.order_id,o.order_id as event_id,o.unlocked_at as earned_at,v.work_id,v.volume_id,e.edition_id,e.format,1 as units,o.item_net::bigint as item_net_centavos,null::bigint as cost_centavos
 from book_sales.orders o join book_sales.editions e using(edition_id) join book_sales.volumes v using(volume_id)
 where e.format='digital' and o.unlocked_at is not null
 union all select o.order_id,d.event_id,d.delivered_at,v.work_id,v.volume_id,e.edition_id,e.format,d.qty,d.qty::bigint*o.item_net,d.qty::bigint*l.cost_centavos
 from book_sales.deliveries d join book_sales.shipments s using(shipment_id) join book_sales.stock_lots l using(lot_id) join book_sales.orders o on o.order_id=s.order_id
 join book_sales.editions e on e.edition_id=o.edition_id join book_sales.volumes v using(volume_id);
create view book_sales.available_stock with(security_invoker=true) as
 select l.*, l.accepted_units-coalesce(used.units,0) as free from book_sales.stock_lots l left join lateral
 (select sum(a.qty) units from book_sales.allocations a join book_sales.orders o using(order_id) where a.lot_id=l.lot_id
 and ((o.status='pending' and o.expires_at>now()) or o.status in ('paid','dispatched','delivered')
 or exists(select 1 from book_sales.shipments s where s.order_id=o.order_id and s.lot_id=l.lot_id))) used on true
 where l.quarantine_at is null and l.received_at<=now();
create function book_sales.ready(e book_sales.editions) returns boolean language sql stable set search_path='' as $$
 select case when e.format='digital' then e.continued_access and exists(select 1 from book_sales.edition_chapters c where c.edition_id=e.edition_id)
 and not exists(select 1 from book_sales.edition_chapters c join customer_catalog.listings l on l.id=c.listing_id
 where c.edition_id=e.edition_id and (l.withdrawn_at<=now() or not exists(select 1 from customer_catalog.chapter_pages p where p.listing_id=l.id)))
 else exists(select 1 from book_sales.available_stock where edition_id=e.edition_id and free>0) end
$$;
create function book_sales.reader(p_actor uuid) returns boolean language sql stable set search_path='' as $$
 select exists(select 1 from public.portal_accounts a where a.user_id=p_actor and a.account_type='reader' and a.status='active')
 and not exists(select 1 from public.staff_roles where user_id=p_actor);
$$;
create function book_sales.reserve(p_order uuid,p_edition uuid,p_qty int) returns boolean language plpgsql set search_path='' as $$
declare lot record; remaining int:=p_qty; n int;
begin
 delete from book_sales.allocations where order_id=p_order;
 for lot in select lot_id,free from book_sales.available_stock where edition_id=p_edition and free>0 order by received_at,lot_id loop
  n:=least(remaining,lot.free); insert into book_sales.allocations values(p_order,lot.lot_id,n); remaining:=remaining-n; exit when remaining=0;
 end loop;
 if remaining>0 then delete from book_sales.allocations where order_id=p_order; return false; end if;
 return true;
end $$;
create function public.book_begin_checkout(p_actor uuid,p_order uuid,p_edition uuid,p_qty integer,p_quote integer,p_ship jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare e book_sales.editions;o book_sales.orders; v book_sales.volumes;
begin
 if not book_sales.reader(p_actor) or p_qty is null or p_qty not between 1 and 99 or p_order is null then return null; end if;
 select * into e from book_sales.editions where edition_id=p_edition for update;
 if not found then return null; end if;
 select * into v from book_sales.volumes where volume_id=e.volume_id;
 select * into o from book_sales.orders where order_id=p_order;
 if found then
   if (o.reader_id,o.edition_id,o.qty,o.offer_revision,o.destination) is distinct from (p_actor,p_edition,p_qty,p_quote,p_ship) then return null; end if;
 else
   if e.offer_revision is distinct from p_quote or now()<e.sale_from or now()>=e.sale_until or e.paused_at is not null or not book_sales.ready(e) then return null; end if;
   if e.format='digital' then
    if p_qty<>1 or p_ship is not null or exists(select 1 from book_sales.orders where reader_id=p_actor and edition_id=p_edition
     and ((unlocked_at is not null and access_revoked_at is null) or (status='pending' and expires_at>now()))) then return null; end if;
   else
    if p_ship is null or jsonb_typeof(p_ship)<>'object' or p_ship-array['first','last','line','city','province','postal','phone','country'] <> '{}'::jsonb
    or p_ship->>'country' is distinct from 'PH' or not(p_ship ?& array['first','last','line','city','province','postal','phone'])
    or exists(select 1 from jsonb_each(p_ship) x where jsonb_typeof(x.value)<>'string' or length(trim(x.value#>>'{}')) not between 1 and 160)
    or p_ship->>'postal' !~ '^[0-9]{4}$' or p_ship->>'phone' !~ '^\+?[0-9]{10,13}$' then return null; end if;
   end if;
   insert into book_sales.orders(order_id,reader_id,edition_id,offer_revision,qty,item_net,unit_tax,shipping,holder_bps,terms_ref,rights_ref,supplier_key,status,expires_at,destination)
    values(p_order,p_actor,p_edition,e.offer_revision,p_qty,e.item_net,e.unit_tax,e.shipping,e.holder_bps,e.terms_ref,e.rights_ref,e.supplier_key,'pending',now()+interval '15 minutes',p_ship) returning * into o;
   if e.format='print' and not book_sales.reserve(p_order,p_edition,p_qty) then raise exception 'Insufficient available stock'; end if;
 end if;
 return jsonb_build_object('order_id',o.order_id,'amount_centavos',o.amount_centavos,'currency','PHP','edition_title',v.title,'quantity',o.qty,'format',e.format,
 'status',case when o.status='pending' and o.expires_at<=now() then 'expired' else o.status end,'expires_at',o.expires_at);
end $$;
create function public.book_confirm_payment(p_provider text,p_charge text,p_order uuid,p_amount bigint,p_currency text,p_confirmed_at timestamptz,p_evidence text)
returns text language plpgsql security definer set search_path='' as $$
declare o book_sales.orders; e book_sales.editions; past book_sales.payments; result text; fulfill boolean;
begin
 if p_provider is null or length(trim(p_provider)) not between 1 and 80 or p_charge is null or length(trim(p_charge)) not between 1 and 200
 or p_evidence is null or length(trim(p_evidence)) not between 1 and 500 or p_amount is null or p_amount<=0 or p_currency is null or length(p_currency)<>3
 or p_confirmed_at is null or p_confirmed_at>now() then raise exception 'Invalid provider evidence'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_provider||'/'||p_charge,0));
 select * into past from book_sales.payments where provider=p_provider and charge=p_charge;
 if found then
  if (past.order_id,past.amount,past.currency,past.confirmed_at) is distinct from (p_order,p_amount,p_currency,p_confirmed_at) then raise exception 'Conflicting provider charge'; end if;
  return 'duplicate';
 end if;
 select x.* into strict e from book_sales.editions x join book_sales.orders y using(edition_id) where y.order_id=p_order for update of x;
 select * into strict o from book_sales.orders where order_id=p_order for update;
 if o.amount_centavos<>p_amount or p_currency<>'PHP' or p_confirmed_at<o.created_at then result:='mismatch';
 elsif o.status not in ('pending','expired') then result:='refund_due';
 else
  fulfill:=book_sales.reader(o.reader_id) and e.paused_at is null and now()>=e.sale_from and now()<e.sale_until;
  if e.format='digital' then
    fulfill:=fulfill and e.continued_access and book_sales.ready(e) and not exists(select 1 from book_sales.orders where reader_id=o.reader_id and edition_id=e.edition_id and unlocked_at is not null and access_revoked_at is null);
  else
    -- Re-plan under the edition lock if the original reservation expired or a reserved lot is quarantined.
    if fulfill and (now()>=o.expires_at or exists(select 1 from book_sales.allocations a join book_sales.stock_lots l using(lot_id)
     where a.order_id=p_order and l.quarantine_at is not null)) then fulfill:=book_sales.reserve(p_order,e.edition_id,o.qty); end if;
  end if;
  result:=case when not fulfill then 'refund_due' when e.format='digital' then 'fulfilled' else 'committed' end;
  update book_sales.orders set status=case result when 'refund_due' then 'refund_due' when 'fulfilled' then 'unlocked' else 'paid' end,
   unlocked_at=case when result='fulfilled' then statement_timestamp() end where order_id=p_order;
 end if;
 insert into book_sales.payments values(p_provider,p_charge,p_order,p_amount,p_currency,p_confirmed_at,p_evidence,result);
 return result;
end $$;
create function book_sales.lock_edition_identity() returns trigger language plpgsql set search_path='' as $$
begin
 if (new.edition_id,new.volume_id,new.format) is distinct from (old.edition_id,old.volume_id,old.format)
 or (new is distinct from old and new.offer_revision<=old.offer_revision) then raise exception 'Create a new edition or advance the offer revision'; end if;
 return new;
end $$;
create trigger book_edition_update before update on book_sales.editions for each row execute function book_sales.lock_edition_identity();
create function book_sales.check_chapter() returns trigger language plpgsql set search_path='' as $$
declare key uuid; w text;
begin
 key:=case when tg_op='DELETE' then old.edition_id else new.edition_id end;
 perform 1 from book_sales.editions where edition_id=key for update;
 if tg_op='UPDATE' and old.edition_id<>new.edition_id then raise exception 'Edition assignment cannot change'; end if;
 if exists(select 1 from book_sales.orders where edition_id=key) then raise exception 'Sold edition contents require a new revision and access resolution'; end if;
 if tg_op='DELETE' then return old; end if;
 select v.work_id into strict w from book_sales.editions e join book_sales.volumes v using(volume_id) where e.edition_id=key and e.format='digital';
 if not exists(select 1 from customer_catalog.listings where id=new.listing_id and work_key=w) then raise exception 'Chapter work differs from edition'; end if;
 return new;
end $$;
create trigger book_chapter_check before insert or update or delete on book_sales.edition_chapters for each row execute function book_sales.check_chapter();

create function book_sales.ship(p_event uuid,p_order uuid,p_lot uuid,p_qty integer,p_at timestamptz,p_ref text) returns boolean language plpgsql set search_path='' as $$
declare o book_sales.orders; past book_sales.shipments; available integer;
begin
 select * into strict o from book_sales.orders where order_id=p_order for update;
 select * into past from book_sales.shipments where shipment_id=p_event;
 if found then return (past.order_id,past.lot_id,past.qty,past.shipped_at,past.carrier_ref) is not distinct from (p_order,p_lot,p_qty,p_at,p_ref); end if;
 select a.qty-coalesce((select sum(s.qty) from book_sales.shipments s where s.order_id=a.order_id and s.lot_id=a.lot_id),0)
 into available from book_sales.allocations a join book_sales.stock_lots l using(lot_id) where a.order_id=p_order and a.lot_id=p_lot and l.quarantine_at is null for share of l;
 if available is null or p_qty not between 1 and available or o.status not in ('paid','dispatched') or p_at>now() or not exists(select 1 from book_sales.payments where order_id=p_order and outcome='committed' and confirmed_at<=p_at) then return false; end if;
 insert into book_sales.shipments values(p_event,p_order,p_lot,p_qty,p_at,p_ref);
 update book_sales.orders set status='dispatched' where order_id=p_order;return true;
end $$;
create function book_sales.deliver(p_event uuid,p_shipment uuid,p_qty int,p_at timestamptz,p_ref text) returns boolean language plpgsql set search_path='' as $$
declare s book_sales.shipments;o book_sales.orders;past book_sales.deliveries;
begin
 select * into strict s from book_sales.shipments where shipment_id=p_shipment;
 select * into strict o from book_sales.orders where order_id=s.order_id for update;
 select * into past from book_sales.deliveries where event_id=p_event;
 if found then return (past.shipment_id,past.qty,past.delivered_at,past.evidence) is not distinct from (p_shipment,p_qty,p_at,p_ref);end if;
 if p_at<s.shipped_at or p_at>now() or o.status<>'dispatched' or p_qty not between 1 and s.qty-coalesce((select sum(qty) from book_sales.deliveries where shipment_id=p_shipment),0) then return false;end if;
 insert into book_sales.deliveries values(p_event,p_shipment,p_qty,p_at,p_ref);
 if o.qty=(select sum(d.qty) from book_sales.deliveries d join book_sales.shipments x using(shipment_id) where x.order_id=o.order_id) then update book_sales.orders set status='delivered' where order_id=o.order_id;end if;
 return true;
end $$;
create function book_sales.check_adjustment() returns trigger language plpgsql set search_path='' as $$
declare o book_sales.orders; p book_sales.payments;
begin
 select * into strict o from book_sales.orders where order_id=new.order_id for update;
 if tg_table_name='sale_credits' then
  if new.effective_at>now() or new.item_net_centavos+(select coalesce(sum(item_net_centavos),0) from book_sales.sale_credits where order_id=o.order_id)>
    (select coalesce(sum(item_net_centavos),0) from book_sales.earned_lines where order_id=o.order_id and earned_at<=new.effective_at)
    then raise exception 'Credit exceeds eligible sales';end if;
 else
  select * into strict p from book_sales.payments where order_id=o.order_id and provider=new.provider and charge=new.charge;
  if new.confirmed_at not between p.confirmed_at and now() or new.amount_centavos+(select coalesce(sum(amount_centavos),0) from book_sales.refunds where provider=new.provider and charge=new.charge)>p.amount then raise exception 'Invalid refund evidence';end if;
  if new.amount_centavos+(select coalesce(sum(amount_centavos),0) from book_sales.refunds where provider=new.provider and charge=new.charge)=p.amount then
    if p.outcome='fulfilled' then update book_sales.orders set access_revoked_at=new.confirmed_at,status='refunded' where order_id=new.order_id;
    elsif o.status='refund_due' and p.outcome='refund_due' then update book_sales.orders set status='refunded' where order_id=new.order_id;
    end if;
  end if;
 end if;
 return new;
end $$;
create trigger book_credit_check before insert on book_sales.sale_credits for each row execute function book_sales.check_adjustment();
create trigger book_refund_check before insert on book_sales.refunds for each row execute function book_sales.check_adjustment();

create function public.book_catalog(p_query text,p_page integer) returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(to_jsonb(offers) order by title,volume_number,format,edition_id),'[]'::jsonb) from
 (select v.title,v.volume_number,e.edition_id,e.format,e.item_net,e.unit_tax,e.shipping,e.offer_revision
 from book_sales.volumes v join book_sales.editions e using(volume_id) where now()>=e.sale_from and now()<e.sale_until and e.paused_at is null
 and book_sales.ready(e) and strpos(lower(v.title),lower(trim(coalesce(p_query,''))))>0 order by title,volume_number,format,edition_id
 limit 25 offset ((greatest(1,least(p_page,100000))-1)*24)) offers;
$$;
create function public.book_orders(p_actor uuid,p_page integer) returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(to_jsonb(receipt) order by created_at desc,order_id),'[]'::jsonb) from (
 select o.order_id,v.title,v.volume_number,e.format,o.qty,o.amount_centavos,o.created_at,o.item_net,o.unit_tax,o.shipping,o.expires_at,
 (select coalesce(sum(f.amount_centavos),0) from book_sales.refunds f where f.order_id=o.order_id) refunded_centavos,
 case when o.status='pending' and o.expires_at<=now() then 'expired' else o.status end as status,
 case when o.unlocked_at is not null and o.access_revoked_at is null and e.continued_access then
 (select jsonb_agg(jsonb_build_object('id',c.listing_id,'position',c.position) order by c.position) from book_sales.edition_chapters c join customer_catalog.listings l on l.id=c.listing_id where c.edition_id=o.edition_id and (l.withdrawn_at is null or l.withdrawn_at>now())) end as chapters
 from book_sales.orders o join book_sales.editions e using(edition_id) join book_sales.volumes v using(volume_id)
 where o.reader_id=p_actor and book_sales.reader(p_actor)
 order by o.created_at desc,o.order_id limit 25 offset ((greatest(1,least(p_page,100000))-1)*24)) receipt
$$;

-- Retain the existing access path for eligible free releases; paid chapters must have an exact entitlement.
alter function public.reader_page(uuid,uuid,integer) rename to reader_free_page_internal;
revoke all on function public.reader_free_page_internal(uuid,uuid,integer) from public,anon,authenticated,service_role;
create function public.reader_page(p_actor uuid,p_listing uuid,p_page integer)
returns table(release_id text,body text,image_key text,page_count integer)
language plpgsql stable security definer set search_path='' as $$
begin
 if not exists(select 1 from book_sales.edition_chapters where listing_id=p_listing) then
  return query select * from public.reader_free_page_internal(p_actor,p_listing,p_page);return;
 end if;
 if not book_sales.reader(p_actor) then return; end if;
 return query select p.release_version_id,p.body,p.image_key,p.page_count from customer_catalog.chapter_pages p
 join customer_catalog.listings l on l.id=p.listing_id and l.source_key=p.release_version_id
 join book_sales.edition_chapters c on c.listing_id=l.id join book_sales.editions e using(edition_id)
 where l.id=p_listing and p.page_no=p_page and e.continued_access and (l.withdrawn_at is null or l.withdrawn_at>now())
 and exists(select 1 from book_sales.orders o where o.edition_id=e.edition_id and o.reader_id=p_actor and o.unlocked_at is not null and o.access_revoked_at is null)
 and p.page_count=(select count(*) from customer_catalog.chapter_pages x where x.listing_id=l.id and x.release_version_id=p.release_version_id and x.page_count=p.page_count);
end $$;
revoke all on all tables in schema book_sales from public,anon,authenticated,service_role;
revoke all on all functions in schema book_sales from public,anon,authenticated,service_role;
revoke all on function public.book_catalog(text,integer),public.book_orders(uuid,integer),public.book_begin_checkout(uuid,uuid,uuid,integer,integer,jsonb),
 public.book_confirm_payment(text,text,uuid,bigint,text,timestamptz,text),public.reader_page(uuid,uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.book_catalog(text,integer),public.book_orders(uuid,integer),public.book_begin_checkout(uuid,uuid,uuid,integer,integer,jsonb),
 public.book_confirm_payment(text,text,uuid,bigint,text,timestamptz,text),public.reader_page(uuid,uuid,integer) to service_role;
create function public.book_offer(p_edition uuid) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('edition_id',e.edition_id,'volume_number',v.volume_number,'title',v.title,'format',e.format,'item_net',e.item_net,
 'unit_tax',e.unit_tax,'shipping',e.shipping,'offer_revision',e.offer_revision,'max_qty',case when e.format='digital' then 1 else least(99,coalesce((select sum(free) from book_sales.available_stock where edition_id=e.edition_id),0)) end)
 from book_sales.editions e join book_sales.volumes v using(volume_id) where e.edition_id=p_edition and now()>=e.sale_from and now()<e.sale_until and e.paused_at is null and book_sales.ready(e);
$$;
create function public.book_library(p_actor uuid,p_page integer) returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(to_jsonb(entry) order by title,volume_number,edition_id),'[]'::jsonb) from (
 select e.edition_id,v.title,v.volume_number,e.continued_access,
 (select jsonb_agg(jsonb_build_object('id',c.listing_id,'position',c.position) order by c.position)
 from book_sales.edition_chapters c join customer_catalog.listings l on l.id=c.listing_id where c.edition_id=e.edition_id and e.continued_access and (l.withdrawn_at is null or l.withdrawn_at>now())) chapters
 from book_sales.orders o join book_sales.editions e using(edition_id) join book_sales.volumes v using(volume_id)
 where o.reader_id=p_actor and book_sales.reader(p_actor) and o.unlocked_at is not null and o.access_revoked_at is null
 order by title,volume_number,edition_id limit 25 offset ((greatest(1,least(p_page,100000))-1)*24)) entry;
$$;
create function public.book_resume_order(p_actor uuid,p_order uuid) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('order_id',o.order_id,'amount_centavos',o.amount_centavos,'edition_title',v.title)
 from book_sales.orders o join book_sales.editions e using(edition_id) join book_sales.volumes v using(volume_id)
 where o.order_id=p_order and o.reader_id=p_actor and book_sales.reader(p_actor) and o.status='pending' and o.expires_at>now()
 and e.paused_at is null and now()>=e.sale_from and now()<e.sale_until;
$$;
revoke all on function public.book_offer(uuid),public.book_library(uuid,integer),public.book_resume_order(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.book_offer(uuid),public.book_library(uuid,integer),public.book_resume_order(uuid,uuid) to service_role;
