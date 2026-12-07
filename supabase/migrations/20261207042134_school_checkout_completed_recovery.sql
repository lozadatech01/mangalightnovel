CREATE OR REPLACE FUNCTION public.book_school_checkout(p_order uuid, p_edition uuid, p_qty integer, p_quote integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare actor uuid:=auth.uid(); e book_sales.editions; o book_sales.orders; result jsonb; outcome text; ship jsonb;
begin
if not book_sales.reader(actor) or not exists(select 1 from auth.users u where u.id=actor and u.email_confirmed_at is not null and u.raw_app_meta_data->>'loxada_demo'='true') then raise insufficient_privilege;end if;
select * into strict e from book_sales.editions where edition_id=p_edition and terms_ref like 'school-demo/%' for update;
if e.format='print' then ship:=jsonb_build_object('first','School','last','Demo','line','Classroom simulation - no shipment','city','Classroom','province','Classroom','postal','0000','phone','0000000000','country','PH');end if;
result:=public.book_begin_checkout(actor,p_order,p_edition,p_qty,p_quote,ship);
if result is null then raise exception 'Classroom offer changed';end if;
select * into strict o from book_sales.orders where order_id=p_order and reader_id=actor and terms_ref like 'school-demo/%' for update;
-- Recover the exact prior classroom purchase, including older payment references and fulfilled print orders.
-- Never confirm a new payment for an existing terminal order.
if o.status in ('paid','unlocked','dispatched','delivered') and exists(select 1 from book_sales.payments p where p.order_id=o.order_id and p.provider='school-demo' and p.amount=o.amount_centavos and p.currency='PHP' and p.confirmed_at is not null and p.outcome in ('fulfilled','committed')) then return result;end if;
if o.status<>'pending' or o.expires_at<=now() then raise exception 'Review classroom offer again';end if;
outcome:=public.book_confirm_payment('school-demo','school-demo/purchase/'||o.order_id,o.order_id,o.amount_centavos,'PHP',greatest(o.created_at,statement_timestamp()),'Internal classroom simulation; no provider charge, transfer or actual funds.');
if outcome not in ('fulfilled','committed') then raise exception 'Classroom checkout failed';end if;
return result||jsonb_build_object('status',case outcome when 'fulfilled' then 'unlocked' else 'paid' end);
end $function$;
