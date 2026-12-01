create or replace function public.department_customer_catalog(p_actor uuid, p_query text, p_page integer) returns jsonb
language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object('items', coalesce((
    select jsonb_agg(jsonb_build_object('id', id, 'title', title, 'label', content_kind || ' · ' || edition_language || ' · Chapter ' || unit_position) order by title, id)
    from (
      select * from customer_catalog.listings l
      where visible_from <= statement_timestamp()
        and (visible_until is null or visible_until > statement_timestamp())
        and (withdrawn_at is null or withdrawn_at > statement_timestamp())

        and (not exists(select 1 from book_sales.edition_chapters c where c.listing_id=l.id)
          or exists(select 1 from book_sales.edition_chapters c join book_sales.editions e using(edition_id)
            join book_sales.orders o using(edition_id) where c.listing_id=l.id and o.reader_id=p_actor
             and e.continued_access and o.unlocked_at is not null and o.access_revoked_at is null))
        and (coalesce(btrim(p_query),'') = '' or strpos(lower(title),lower(btrim(p_query))) > 0)
      order by title,id limit 25 offset ((p_page - 1) * 24)
    ) page
  ), '[]'::jsonb), 'access', 'null'::jsonb)
  where p_page between 1 and 100000 and length(coalesce(p_query,'')) <= 100
    and exists (select 1 from public.portal_accounts a where a.user_id = p_actor
      and a.account_type = 'reader' and a.status = 'active')
    and not exists (select 1 from public.staff_roles s where s.user_id = p_actor)
$$;

create or replace function public.book_orders(p_actor uuid,p_page integer) returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(to_jsonb(receipt) order by created_at desc,order_id),'[]'::jsonb) from (
 select o.order_id,v.title,v.volume_number,e.format,o.qty,o.amount_centavos,o.created_at,o.item_net,o.unit_tax,o.shipping,o.expires_at,
 exists(select 1 from book_sales.payments p where p.order_id=o.order_id and p.outcome in ('refund_due','mismatch')
  and p.amount>coalesce((select sum(f.amount_centavos) from book_sales.refunds f where f.provider=p.provider and f.charge=p.charge),0)) as payment_issue,
 (select coalesce(sum(f.amount_centavos),0) from book_sales.refunds f where f.order_id=o.order_id) refunded_centavos,
 case when o.status='pending' and o.expires_at<=now() then 'expired' else o.status end as status,
 case when o.unlocked_at is not null and o.access_revoked_at is null and e.continued_access then
 (select jsonb_agg(jsonb_build_object('id',c.listing_id,'position',c.position) order by c.position) from book_sales.edition_chapters c join customer_catalog.listings l on l.id=c.listing_id where c.edition_id=o.edition_id and (l.withdrawn_at is null or l.withdrawn_at>now())) end as chapters
 from book_sales.orders o join book_sales.editions e using(edition_id) join book_sales.volumes v using(volume_id)
 where o.reader_id=p_actor and book_sales.reader(p_actor)
 order by o.created_at desc,o.order_id limit 25 offset ((greatest(1,least(p_page,100000))-1)*24)) receipt
$$;
