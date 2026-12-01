-- A digital offer becomes saleable only after every exact chapter has a complete verified page set.
create or replace function book_sales.ready(e book_sales.editions) returns boolean language sql stable set search_path='' as $$
 select case when e.format='digital' then e.continued_access
 and exists(select 1 from book_sales.edition_chapters c where c.edition_id=e.edition_id)
 and not exists(select 1 from book_sales.edition_chapters c join customer_catalog.listings l on l.id=c.listing_id
 where c.edition_id=e.edition_id and (l.withdrawn_at<=now() or l.visible_from>now() or not exists(
 select 1 from customer_catalog.chapter_pages p where p.listing_id=l.id and p.release_version_id=l.source_key
 group by p.page_count having count(*)=p.page_count)))
 else exists(select 1 from book_sales.available_stock where edition_id=e.edition_id and free>0) end
$$;
create or replace view book_sales.available_stock with(security_invoker=true) as
 select l.*,l.accepted_units-coalesce(used.units,0) as free from book_sales.stock_lots l left join lateral
 (select sum(case when ((o.status='pending' and o.expires_at>now()) or o.status in ('paid','dispatched','delivered')) then a.qty
 else coalesce((select sum(s.qty) from book_sales.shipments s where s.order_id=a.order_id and s.lot_id=a.lot_id),0) end)::bigint as units
 from book_sales.allocations a join book_sales.orders o using(order_id) where a.lot_id=l.lot_id) used on true
 where l.quarantine_at is null and l.received_at<=now();
-- Original payments, terms, and earned lines survive refunds. An overcharge refund belongs to its own payment.
create function book_sales.apply_print_refund() returns trigger language plpgsql set search_path='' as $$
begin
 if exists(select 1 from book_sales.payments p where p.order_id=new.order_id and p.provider=new.provider and p.charge=new.charge
 and p.outcome='committed' and p.amount=(select sum(f.amount_centavos) from book_sales.refunds f where f.provider=p.provider and f.charge=p.charge)) then
 update book_sales.orders set status='refunded' where order_id=new.order_id;
 end if;
 return null;
end $$;
create trigger print_refund after insert on book_sales.refunds for each row execute function book_sales.apply_print_refund();
create table book_sales.returns(
 return_id uuid primary key, delivery_id uuid not null references book_sales.deliveries,
 received_at timestamptz not null, received_units integer not null check(received_units>0),sellable_units integer not null check(sellable_units between 0 and received_units),
 inspection_ref text not null unique check(trim(inspection_ref)<>'')
);
create function book_sales.receive_return(p_id uuid,p_delivery uuid,p_when timestamptz,p_units int,p_sellable int,p_proof text)
returns boolean language plpgsql set search_path='' as $$
declare d book_sales.deliveries;s book_sales.shipments;l book_sales.stock_lots;past book_sales.returns;
begin
 select * into strict d from book_sales.deliveries where event_id=p_delivery for update;
 select * into past from book_sales.returns where return_id=p_id;
 if found then return (past.delivery_id,past.received_at,past.received_units,past.sellable_units,past.inspection_ref) is not distinct from (p_delivery,p_when,p_units,p_sellable,p_proof);end if;
 if p_when not between d.delivered_at and now() or p_units not between 1 and d.qty-coalesce((select sum(received_units) from book_sales.returns where delivery_id=p_delivery),0) then return false;end if;
 select * into strict s from book_sales.shipments where shipment_id=d.shipment_id;
 select * into strict l from book_sales.stock_lots where lot_id=s.lot_id;
 insert into book_sales.returns values(p_id,p_delivery,p_when,p_units,p_sellable,p_proof);
 if p_sellable>0 then insert into book_sales.stock_lots(lot_id,edition_id,location,received_at,accepted_units,cost_centavos,acceptance_ref)
 values(p_id,l.edition_id,l.location,p_when,p_sellable,l.cost_centavos,'return/'||p_id);end if;
 return true;
end $$;
-- Freeze the title/volume details shown on original receipts and retain the accepted acquisition cost.
create function book_sales.immutable_volume() returns trigger language plpgsql set search_path='' as $$
begin
 if exists(select 1 from book_sales.editions e join book_sales.orders o using(edition_id) where e.volume_id=old.volume_id)
 and (new.volume_id,new.work_id,new.volume_number,new.title) is distinct from (old.volume_id,old.work_id,old.volume_number,old.title) then raise exception 'Preserve sold volume identity';end if;return new;
end $$;
create trigger preserve_volume before update on book_sales.volumes for each row execute function book_sales.immutable_volume();
create function book_sales.immutable_lot() returns trigger language plpgsql set search_path='' as $$
begin
 if (new.lot_id,new.edition_id,new.location,new.received_at,new.accepted_units,new.cost_centavos,new.acceptance_ref)
 is distinct from (old.lot_id,old.edition_id,old.location,old.received_at,old.accepted_units,old.cost_centavos,old.acceptance_ref) then raise exception 'Preserve accepted lot quantities and cost';end if;return new;
end $$;
create trigger preserve_lot before update on book_sales.stock_lots for each row execute function book_sales.immutable_lot();
create view book_sales.digital_supplier_statement with(security_invoker=true) as
 with activity as (
 select order_id,earned_at as at,item_net_centavos as earned,0::bigint as credit from book_sales.earned_lines where format='digital'
 union all select c.order_id,c.effective_at,0::bigint,c.item_net_centavos from book_sales.sale_credits c
 join book_sales.orders o using(order_id) join book_sales.editions e using(edition_id) where e.format='digital'
 ), monthly as (select a.order_id,o.supplier_key,o.terms_ref,o.holder_bps,date_trunc('month',a.at at time zone 'Asia/Manila')::date as month,
 sum(earned) earned,sum(credit) credit from activity a join book_sales.orders o using(order_id) group by 1,2,3,4,5),
 balance as (select m.*,round(sum(earned-credit) over(partition by order_id order by month)*holder_bps/10000) as due from monthly m),
 movements as (select *,due-coalesce(lag(due) over(partition by order_id order by month),0) as holder from balance)
 select supplier_key,terms_ref,month,sum(earned) as earned_centavos,sum(credit) as credited_centavos,sum(holder) as rights_holder_centavos,
 sum(earned-credit-holder) as loxada_before_provider_fees_centavos from movements group by 1,2,3;
revoke all on all tables in schema book_sales from public,anon,authenticated,service_role;
revoke all on all functions in schema book_sales from public,anon,authenticated,service_role;

create or replace function book_sales.deliver(p_event uuid,p_shipment uuid,p_qty int,p_at timestamptz,p_ref text) returns boolean language plpgsql set search_path='' as $$
declare s book_sales.shipments;o book_sales.orders;past book_sales.deliveries;
begin
 select * into strict s from book_sales.shipments where shipment_id=p_shipment;
 select * into strict o from book_sales.orders where order_id=s.order_id for update;
 select * into past from book_sales.deliveries where event_id=p_event;
 if found then return (past.shipment_id,past.qty,past.delivered_at,past.evidence) is not distinct from (p_shipment,p_qty,p_at,p_ref);end if;
 if p_at<s.shipped_at or p_at>now() or o.status not in ('dispatched','refunded') or p_qty not between 1 and s.qty-coalesce((select sum(qty) from book_sales.deliveries where shipment_id=p_shipment),0) then return false;end if;
 insert into book_sales.deliveries values(p_event,p_shipment,p_qty,p_at,p_ref);
 if o.status<>'refunded' and o.qty=(select sum(d.qty) from book_sales.deliveries d join book_sales.shipments x using(shipment_id) where x.order_id=o.order_id) then update book_sales.orders set status='delivered' where order_id=o.order_id;end if;
 return true;
end $$;
