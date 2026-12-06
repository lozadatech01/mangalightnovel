CREATE OR REPLACE FUNCTION public.book_confirm_payment(p_provider text, p_charge text, p_order uuid, p_amount bigint, p_currency text, p_confirmed_at timestamp with time zone, p_evidence text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare o book_sales.orders; e book_sales.editions; past book_sales.payments; result text; fulfill boolean;
begin
 if p_provider is null or length(trim(p_provider)) not between 1 and 80 or p_charge is null or length(trim(p_charge)) not between 1 and 200
 or p_evidence is null or length(trim(p_evidence)) not between 1 and 500 or p_amount is null or p_amount<=0 or p_currency is null or length(p_currency)<>3
 or p_confirmed_at is null or p_confirmed_at>clock_timestamp() then raise exception 'Invalid provider evidence'; end if;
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
end $function$
;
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
if o.status in ('paid','unlocked') and exists(select 1 from book_sales.payments p where p.order_id=o.order_id and p.provider='school-demo' and p.charge='school-demo/purchase/'||o.order_id) then return result;end if;
if o.status<>'pending' or o.expires_at<=now() then raise exception 'Review classroom offer again';end if;
outcome:=public.book_confirm_payment('school-demo','school-demo/purchase/'||o.order_id,o.order_id,o.amount_centavos,'PHP',greatest(o.created_at,statement_timestamp()),'Internal classroom simulation; no provider charge, transfer or actual funds.');
if outcome not in ('fulfilled','committed') then raise exception 'Classroom checkout failed';end if;
return result||jsonb_build_object('status',case outcome when 'fulfilled' then 'unlocked' else 'paid' end);
end $function$
;
;
