create function public.book_fulfillment(p_staff uuid,p_page integer) returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at,x.order_id),'[]'::jsonb) from (
 select o.order_id,o.created_at,v.title,v.volume_number,o.qty,o.destination,o.status,
 (select jsonb_agg(jsonb_build_object('lot',a.lot_id,'location',l.location,'available',a.qty-coalesce((select sum(s.qty) from book_sales.shipments s where s.order_id=o.order_id and s.lot_id=a.lot_id),0)))
  from book_sales.allocations a join book_sales.stock_lots l using(lot_id) where a.order_id=o.order_id and l.quarantine_at is null) lots,
 (select jsonb_agg(jsonb_build_object('shipment',s.shipment_id,'ref',s.carrier_ref,'remaining',s.qty-coalesce((select sum(d.qty) from book_sales.deliveries d where d.shipment_id=s.shipment_id),0)))
  from book_sales.shipments s where s.order_id=o.order_id) shipments
 from book_sales.orders o join book_sales.editions e using(edition_id) join book_sales.volumes v using(volume_id)
 where e.format='print' and (o.status in ('paid','dispatched') or (o.status='refunded' and exists(select 1 from book_sales.shipments s where s.order_id=o.order_id and s.qty>coalesce((select sum(d.qty) from book_sales.deliveries d where d.shipment_id=s.shipment_id),0))))
 and exists(select 1 from public.staff_roles where user_id=p_staff and role='dept_admin') order by o.created_at,o.order_id limit 25 offset ((greatest(1,least(p_page,100000))-1)*24)) x;
$$;
create function public.book_record_fulfillment(p_staff uuid,p_event uuid,p_order uuid,p_target uuid,p_qty integer,p_at timestamptz,p_evidence text,p_action text)
returns boolean language plpgsql security definer set search_path='' as $$
begin
 if not exists(select 1 from public.staff_roles where user_id=p_staff and role='dept_admin') then return false;end if;
 if p_evidence is null or length(trim(p_evidence)) not between 3 and 160 then return false;end if;
 if p_action='ship' then return book_sales.ship(p_event,p_order,p_target,p_qty,p_at,trim(p_evidence));
 elsif p_action='deliver' and exists(select 1 from book_sales.shipments where shipment_id=p_target and order_id=p_order) then
 return book_sales.deliver(p_event,p_target,p_qty,p_at,trim(p_evidence));end if;
 return false;
end $$;
create function book_sales.confirm_refund(p_id uuid,p_order uuid,p_provider text,p_charge text,p_ref text,p_at timestamptz,p_amount bigint,p_proof text)
returns boolean language plpgsql security invoker set search_path='' as $$
declare past book_sales.refunds;
begin
 perform pg_advisory_xact_lock(hashtextextended(p_provider||'/'||p_ref,2));
 select * into past from book_sales.refunds where provider=p_provider and provider_ref=p_ref;
 if found then return (past.order_id,past.charge,past.confirmed_at,past.amount_centavos) is not distinct from (p_order,p_charge,p_at,p_amount);end if;
 insert into book_sales.refunds values(p_id,p_order,p_provider,p_charge,p_ref,p_at,p_amount,p_proof);
 return true;
end $$;
revoke all on function book_sales.confirm_refund(uuid,uuid,text,text,text,timestamptz,bigint,text) from public,anon,authenticated,service_role;
revoke all on function public.book_fulfillment(uuid,integer),public.book_record_fulfillment(uuid,uuid,uuid,uuid,integer,timestamptz,text,text) from public,anon,authenticated,service_role;
grant execute on function public.book_fulfillment(uuid,integer),public.book_record_fulfillment(uuid,uuid,uuid,uuid,integer,timestamptz,text,text) to service_role;
