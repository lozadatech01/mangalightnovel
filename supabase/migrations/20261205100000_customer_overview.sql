-- Slice 12C: customer home summary. All counters belong exclusively to the authenticated customer.
create function public.manga_customer_overview()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=auth.uid();
begin
 if actor is null or not exists(select 1 from auth.users u join public.portal_accounts a on a.user_id=u.id where u.id=actor and u.email_confirmed_at is not null and a.account_type='reader' and a.status='active') or exists(select 1 from public.staff_roles where user_id=actor) then raise insufficient_privilege;end if;
 return jsonb_build_object('observed_at',statement_timestamp(),'digital_editions',(select count(distinct o.edition_id) from book_sales.orders o join book_sales.editions e on e.edition_id=o.edition_id where o.reader_id=actor and e.format='digital' and e.continued_access and o.unlocked_at is not null and o.access_revoked_at is null),
 'pending_orders',(select count(*) from book_sales.orders where reader_id=actor and status='pending' and expires_at>statement_timestamp()),
 'print_orders',(select count(*) from book_sales.orders o join book_sales.editions e on e.edition_id=o.edition_id where o.reader_id=actor and e.format='print' and o.status in ('paid','dispatched')),
 'open_support',(select count(*) from book_sales.support_request q join book_sales.orders o on o.order_id=q.order_id where o.reader_id=actor and q.closed_at is null),
 'orders',(select count(*) from book_sales.orders where reader_id=actor));
end $$;
revoke all on function public.manga_customer_overview() from public,anon,authenticated,service_role;
grant execute on function public.manga_customer_overview() to authenticated;
