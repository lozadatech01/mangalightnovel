create function public.author_prepared_delivery_counts(p_actor uuid,p_item uuid,p_revision integer) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare k text; result jsonb;
begin
 k:=supply_work.author_draft_kind(p_actor,p_item);
 if k is null then return '[]'::jsonb;end if;
 select coalesce(jsonb_agg(jsonb_build_object('delivery',x.id,'ready',x.n) order by x.id),'[]'::jsonb) into result
 from (
 select d.id,count(*) n
 from public.supplier_chapter_deliveries(p_actor,p_item) d
 join supply_work.items i on i.id=p_item and i.head=p_revision
 join book_sales.digital_delivery_plan p on p.item_id=i.id and p.revision=i.head and p.approval_id is null and p.revoked_at is null and p.expires_at>now()
 join supply_work.author_draft_page a on a.item_id=i.id and a.kind=k and d.kind=k and a.volume_no=p.volume_number and a.chapter_no=d.unit_position and a.page_no between 1 and d.page_count
 where not(a.page_no=any(d.received))
 group by d.id
 ) x;
 return result;
end $$;
revoke all on function public.author_prepared_delivery_counts(uuid,uuid,integer) from public,anon,authenticated;
grant execute on function public.author_prepared_delivery_counts(uuid,uuid,integer) to service_role;
