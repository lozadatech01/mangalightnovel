CREATE OR REPLACE FUNCTION public.book_begin_checkout(p_actor uuid, p_order uuid, p_edition uuid, p_qty integer, p_quote integer, p_ship jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare e book_sales.editions;o book_sales.orders; v book_sales.volumes;
begin
 if not book_sales.reader(p_actor) or p_qty is null or p_qty not between 1 and 99 or p_order is null then return null; end if;
 select * into e from book_sales.editions where edition_id=p_edition for update;
 if not found then return null; end if;
 if e.terms_ref like 'school-demo/%' and not exists(select 1 from auth.users u where u.id=p_actor and u.email_confirmed_at is not null and u.raw_app_meta_data->>'loxada_demo'='true') then return null;end if;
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
end $function$
;
CREATE OR REPLACE FUNCTION public.paymongo_claim_checkout(p_order uuid, p_amount bigint, p_live boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare inserted integer;ref payment_bridge.checkout_sessions;
begin
 if p_live and exists(select 1 from book_sales.orders o where o.order_id=p_order and (o.terms_ref like 'school-demo/%' or exists(select 1 from auth.users u where u.id=o.reader_id and u.raw_app_meta_data->>'loxada_demo'='true'))) then raise exception 'Live payment is prohibited for school demo orders';end if;
 insert into payment_bridge.checkout_sessions(order_id,amount_centavos,live,provider) values(p_order,p_amount,p_live,'paymongo') on conflict(order_id) do nothing;
 get diagnostics inserted=row_count;
 select * into strict ref from payment_bridge.checkout_sessions where order_id=p_order;
 if (ref.amount_centavos,ref.live,ref.provider) is distinct from (p_amount,p_live,'paymongo'::text) then raise exception 'Checkout terms or provider mismatch';end if;
 return jsonb_build_object('new',inserted=1,'checkout_url',ref.checkout_url);
end $function$
;
;
