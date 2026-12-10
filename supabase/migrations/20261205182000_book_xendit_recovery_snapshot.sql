-- Ordered after checkout bridge. Hosted migration 20261205111440.
create function public.book_xendit_recovery_snapshot(p_actor uuid,p_order uuid)
returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('state',o.status,'request_id',case when o.status in ('pending','expired') and c.amount_centavos=o.amount_centavos then c.session_id end,'amount_centavos',case when o.status in ('pending','expired') and c.amount_centavos=o.amount_centavos then c.amount_centavos end)
 from book_sales.orders o left join payment_bridge.checkout_sessions c on c.order_id=o.order_id and c.provider='xendit' and not c.live
 where o.order_id=p_order and o.reader_id=p_actor and book_sales.reader(p_actor)
$$;
revoke all on function public.book_xendit_recovery_snapshot(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.book_xendit_recovery_snapshot(uuid,uuid) to service_role;
