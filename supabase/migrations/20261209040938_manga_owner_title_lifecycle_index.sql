create function public.manga_my_title_lifecycle(p_items uuid[]) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=auth.uid(); role_name text;
begin
 role_name:=supply_work.active_role(actor);
 if actor is null or role_name is null or role_name not in ('creator','publisher')
 or not exists(select 1 from auth.users u where u.id=actor and u.email_confirmed_at is not null)
 or p_items is null or cardinality(p_items)>25 then return null;end if;
 return coalesce((select jsonb_agg(jsonb_build_object(
 'id',i.id,'revision',i.head,'feedback',exists(select 1 from supply_work.feedback f where f.item_id=i.id and f.revision=i.head and nullif(btrim(f.message),'') is not null),
 'digital',case when r.state='submitted' then public.book_supplier_digital_status(i.id,i.head) else null end,
 'published_count',rel.published_count,'current_print',rel.current_print,
 'print_quote',exists(select 1 from commercial_work.print_quote q where q.item_id=i.id and q.revision=i.head),
 'print_contract',exists(select 1 from commercial_work.request q join commercial_work.contract c on c.request_id=q.id where q.item_id=i.id and q.revision=i.head)
 ) order by i.updated_at desc,i.id)
 from supply_work.items i join supply_work.revisions r on r.item_id=i.id and r.revision=i.head
 cross join lateral (
 select count(distinct x.edition_id) filter(where e.sale_from<=now()) as published_count,
 coalesce(bool_or(x.format='print' and x.revision=i.head and e.sale_from<=now()),false) as current_print
 from (
 select a.edition_id,a.revision,'digital'::text format from book_sales.release_approvals a where a.item_id=i.id and a.edition_id is not null
 union all
 select pr.edition_id,q.revision,'print'::text format from commercial_work.request q join commercial_work.delivery d on d.request_id=q.id join commercial_work.print_receipt pr on pr.delivery_id=d.id where q.item_id=i.id
 ) x join book_sales.editions e on e.edition_id=x.edition_id and e.format=x.format
 ) rel
 where i.id=any(p_items) and i.owner_id=actor and i.supplier_role=role_name
 ),'[]'::jsonb);
end $$;
revoke all on function public.manga_my_title_lifecycle(uuid[]) from public,anon,service_role;
grant execute on function public.manga_my_title_lifecycle(uuid[]) to authenticated;
