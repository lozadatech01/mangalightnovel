create or replace function public.manga_my_payouts() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare viewer_id uuid:=auth.uid();begin
 if viewer_id is null or not exists(select 1 from auth.users u join public.portal_accounts a on a.user_id=u.id where u.id=viewer_id and u.email_confirmed_at is not null and a.status='active' and (a.account_type in ('creator','publisher') or exists(select 1 from public.supplier_relationships s where s.user_id=viewer_id and s.supplier_type in ('creator','publisher') and s.status='completed'))) then raise insufficient_privilege;end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('id',q.id,'through_month',q.through_month,'amount',q.amount,'confirmed_at',z.confirmed_at,'reference',z.provider_ref) order by z.confirmed_at desc),'[]'::jsonb) from book_settlement.payout_request q join book_settlement.payout_resolution z on z.request_id=q.id where q.supplier_id=viewer_id and z.outcome='confirmed');
end $$;

revoke all on function public.manga_my_payouts() from public,anon,service_role;grant execute on function public.manga_my_payouts() to authenticated;
