-- Slice 12A: role-gated operational overview using existing work queues.
create function public.manga_admin_overview()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare settlements jsonb; 
begin
 perform commercial_work.admin();
 settlements:=public.commercial_settlement_workspace('all',1,null)->'summary';
 
 return jsonb_build_object(
 'observed_at',statement_timestamp(),
 'pending_applications',(select count(*) from public.supplier_applications where status='pending'),
 'needs_info_applications',(select count(*) from public.supplier_applications where status='needs_info'),
 'accepted_invitations',(select count(*) from public.supplier_relationships where status='accepted'),
 'unread_conversations',(select count(*) from public.supplier_relationships where status in ('invited','discussing','accepted','completed') and last_sender_kind='supplier' and last_message_at is not null and (admin_read_at is null or admin_read_at<last_message_at)),
 'submitted_items',(select count(*) from supply_work.items i join supply_work.revisions r on r.item_id=i.id and r.revision=i.head where r.state='submitted'),
 'deliveries_to_review',(select count(*) from commercial_work.delivery d join commercial_work.contract c on c.request_id=d.request_id where not exists(select 1 from commercial_work.acceptance a where a.delivery_id=d.id)),
 'settlements_to_transfer',(settlements->>'transfer_count')::bigint,
 'settlements_to_reconcile',(settlements->>'reconciliation_count')::bigint,
 'settlement_mismatches',(settlements->>'mismatch_count')::bigint,
 'open_support',(select count(*) from book_sales.support_request where closed_at is null),
 'print_to_dispatch',(select count(*) from book_sales.orders o join book_sales.editions e on e.edition_id=o.edition_id where e.format='print' and o.status='paid'),
 'print_in_transit',(select count(*) from book_sales.orders o join book_sales.editions e on e.edition_id=o.edition_id where e.format='print' and o.status='dispatched'),
 'access_remedies',(public.book_digital_remedy_workspace('open',1)->'summary'->>'open')::bigint);
end $$;
revoke all on function public.manga_admin_overview() from public,anon,authenticated,service_role;
grant execute on function public.manga_admin_overview() to authenticated;
