CREATE OR REPLACE FUNCTION public.book_catalog(p_query text, p_page integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select coalesce(jsonb_agg(to_jsonb(offers) order by title,volume_number,format,edition_id),'[]'::jsonb) from
 (select v.title,v.volume_number,e.edition_id,e.format,e.item_net,e.unit_tax,e.shipping,e.offer_revision,(e.terms_ref like 'school-demo/%') as school_demo
 from book_sales.volumes v join book_sales.editions e using(volume_id) where now()>=e.sale_from and now()<e.sale_until and e.paused_at is null
 and book_sales.ready(e) and strpos(lower(v.title),lower(trim(coalesce(p_query,''))))>0 order by title,volume_number,format,edition_id
 limit 25 offset ((greatest(1,least(p_page,100000))-1)*24)) offers;
$function$
;
CREATE OR REPLACE FUNCTION public.book_offer(p_edition uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select jsonb_build_object('edition_id',e.edition_id,'volume_number',v.volume_number,'title',v.title,'format',e.format,'item_net',e.item_net,
 'unit_tax',e.unit_tax,'shipping',e.shipping,'offer_revision',e.offer_revision,'school_demo',e.terms_ref like 'school-demo/%','max_qty',case when e.format='digital' then 1 else least(99,coalesce((select sum(free) from book_sales.available_stock where edition_id=e.edition_id),0)) end)
 from book_sales.editions e join book_sales.volumes v using(volume_id) where e.edition_id=p_edition and now()>=e.sale_from and now()<e.sale_until and e.paused_at is null and book_sales.ready(e);
$function$
;
CREATE OR REPLACE FUNCTION public.book_resume_order(p_actor uuid, p_order uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select jsonb_build_object('order_id',o.order_id,'amount_centavos',o.amount_centavos,'edition_title',v.title)
 from book_sales.orders o join book_sales.editions e using(edition_id) join book_sales.volumes v using(volume_id)
 where o.order_id=p_order and o.reader_id=p_actor and book_sales.reader(p_actor) and o.status='pending' and o.expires_at>now()
 and o.terms_ref not like 'school-demo/%' and e.paused_at is null and now()>=e.sale_from and now()<e.sale_until;
$function$
;
CREATE OR REPLACE FUNCTION public.paymongo_claim_checkout(p_order uuid, p_amount bigint, p_live boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare inserted integer;ref payment_bridge.checkout_sessions;
begin
 if exists(select 1 from book_sales.orders o where o.order_id=p_order and o.terms_ref like 'school-demo/%') then raise exception 'External checkout prohibited for classroom order';end if;
 if p_live and exists(select 1 from book_sales.orders o where o.order_id=p_order and (o.terms_ref like 'school-demo/%' or exists(select 1 from auth.users u where u.id=o.reader_id and u.raw_app_meta_data->>'loxada_demo'='true'))) then raise exception 'Live payment is prohibited for school demo orders';end if;
 insert into payment_bridge.checkout_sessions(order_id,amount_centavos,live,provider) values(p_order,p_amount,p_live,'paymongo') on conflict(order_id) do nothing;
 get diagnostics inserted=row_count;
 select * into strict ref from payment_bridge.checkout_sessions where order_id=p_order;
 if (ref.amount_centavos,ref.live,ref.provider) is distinct from (p_amount,p_live,'paymongo'::text) then raise exception 'Checkout terms or provider mismatch';end if;
 return jsonb_build_object('new',inserted=1,'checkout_url',ref.checkout_url);
end $function$
;
CREATE OR REPLACE FUNCTION public.xendit_claim_checkout(p_order uuid, p_amount bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare inserted integer;ref payment_bridge.checkout_sessions;
begin
 if exists(select 1 from book_sales.orders o where o.order_id=p_order and o.terms_ref like 'school-demo/%') then raise exception 'External checkout prohibited for classroom order';end if;
 if p_amount is null or p_amount not between 100 and 10000000 then raise exception 'Unsupported test amount';end if;
 insert into payment_bridge.checkout_sessions(order_id,amount_centavos,live,provider) values(p_order,p_amount,false,'xendit') on conflict(order_id) do nothing;
 get diagnostics inserted=row_count;
 select * into strict ref from payment_bridge.checkout_sessions where order_id=p_order;
 if (ref.amount_centavos,ref.live,ref.provider) is distinct from (p_amount,false,'xendit'::text) then raise exception 'Checkout terms or provider mismatch';end if;
 return jsonb_build_object('new',inserted=1,'checkout_url',ref.checkout_url);
end $function$
;
create function public.book_school_checkout(p_order uuid,p_edition uuid,p_qty integer,p_quote integer) returns jsonb language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); e book_sales.editions; o book_sales.orders; result jsonb; outcome text; ship jsonb;
begin
if not book_sales.reader(actor) or not exists(select 1 from auth.users u where u.id=actor and u.email_confirmed_at is not null and u.raw_app_meta_data->>'loxada_demo'='true') then raise insufficient_privilege;end if;
select * into strict e from book_sales.editions where edition_id=p_edition and terms_ref like 'school-demo/%' for update;
if e.format='print' then ship:=jsonb_build_object('first','School','last','Demo','line','Classroom simulation - no shipment','city','Classroom','province','Classroom','postal','0000','phone','0000000000','country','PH');end if;
result:=public.book_begin_checkout(actor,p_order,p_edition,p_qty,p_quote,ship);
if result is null then raise exception 'Classroom offer changed';end if;
select * into strict o from book_sales.orders where order_id=p_order and reader_id=actor and terms_ref like 'school-demo/%' for update;
if o.status in ('paid','unlocked') and exists(select 1 from book_sales.payments p where p.order_id=o.order_id and p.provider='school-demo' and p.charge='school-demo/purchase/'||o.order_id) then return result;end if;
if o.status<>'pending' or o.expires_at<=now() then raise exception 'Review classroom offer again';end if;
outcome:=public.book_confirm_payment('school-demo','school-demo/purchase/'||o.order_id,o.order_id,o.amount_centavos,'PHP',now(),'Internal classroom simulation; no provider charge, transfer or actual funds.');
if outcome not in ('fulfilled','committed') then raise exception 'Classroom checkout failed';end if;
return result||jsonb_build_object('status',case outcome when 'fulfilled' then 'unlocked' else 'paid' end);
end $$;
revoke all on function public.book_school_checkout(uuid,uuid,integer,integer) from public,anon,authenticated,service_role;
grant execute on function public.book_school_checkout(uuid,uuid,integer,integer) to authenticated;;
