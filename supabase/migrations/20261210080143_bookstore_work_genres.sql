create table if not exists manga_analytics.work_genres (
 work_id text not null,
 genre text not null check (genre in ('action','adventure','comedy','drama','fantasy','horror','mystery','romance','sci-fi','slice-of-life')),
 primary key (work_id,genre)
);
alter table manga_analytics.work_genres enable row level security;
revoke all on manga_analytics.work_genres from public, anon, authenticated;
grant select,insert,update,delete on manga_analytics.work_genres to service_role;
create index if not exists work_genres_genre_idx on manga_analytics.work_genres(genre,work_id);
insert into manga_analytics.work_genres(work_id,genre)
select w.work_id, g.genre from manga_analytics.dim_work w join (values
 ('print/8ebe7bbd-3911-47d9-8958-5414ade9a89e','slice-of-life'),
 ('print/8ebe7bbd-3911-47d9-8958-5414ade9a89e','adventure'),
 ('print/92af615b-14c2-43f1-90a3-313b26458550','slice-of-life'),
 ('print/92af615b-14c2-43f1-90a3-313b26458550','drama'),
 ('print/a169d1e3-8b33-4c9e-af84-a0c07d2b27be','sci-fi'),
 ('print/a169d1e3-8b33-4c9e-af84-a0c07d2b27be','slice-of-life'),
 ('print/6941f3f2-698e-42fa-97f0-5150f6651430','mystery'),
 ('print/6941f3f2-698e-42fa-97f0-5150f6651430','adventure'),
 ('print/ad2bca26-4be6-9667-1a24-642932124f6f','mystery'),
 ('print/ad2bca26-4be6-9667-1a24-642932124f6f','adventure')
) g(work_id,genre) on w.work_id=g.work_id on conflict do nothing;
CREATE OR REPLACE FUNCTION public.public_bookstore_genre(p_query text, p_kind text, p_format text, p_page integer, p_work text DEFAULT NULL::text, p_genre text DEFAULT 'all'::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
with eligible as (
 select v.work_id,w.title,upper(w.content_kind) as kind,e.edition_id id,v.volume_number as position,e.format,
 (e.item_net::bigint+e.unit_tax) price,e.shipping,(e.terms_ref like 'school-demo/%') demo,
 false owned
 from book_sales.volumes v join book_sales.editions e using(volume_id) join manga_analytics.dim_work w on w.work_id=v.work_id
 where (p_work is null or v.work_id=p_work) and now()>=e.sale_from and now()<e.sale_until and e.paused_at is null and book_sales.ready(e)

), matching as (
 select * from eligible where (p_work is not null or (strpos(lower(title),lower(trim(coalesce(p_query,''))))>0 and (p_kind='all' or kind=p_kind) and (p_format='all' or format=p_format) and (p_genre='all' or exists(select 1 from manga_analytics.work_genres g where g.work_id=eligible.work_id and g.genre=p_genre))))
), grouped as (
 select work_id,title,kind,count(distinct position) filter(where format<>'free') volume_count,
 count(*) filter(where format='free') free_count, array_agg(distinct format order by format) formats,min(price) min_price,max(price) max_price,
 bool_or(owned) owned,bool_and(demo) demo,
 array(select g.genre from manga_analytics.work_genres g where g.work_id=matching.work_id order by g.genre) genres
 from matching group by work_id,title,kind
), title_page as (
 select * from grouped order by lower(title),work_id limit 25 offset ((greatest(1,least(p_page,100000))-1)*24)
), detail_page as (
 select m.*,null::uuid read_id
 from matching m where p_work is not null order by position,format,id limit 25 offset ((greatest(1,least(p_page,100000))-1)*24)
)
select jsonb_build_object('titles',case when p_work is null then coalesce((select jsonb_agg(to_jsonb(t) order by lower(t.title),t.work_id) from title_page t),'[]'::jsonb) else '[]'::jsonb end,
 'title',case when p_work is not null then (select to_jsonb(g) from grouped g limit 1) end,
 'entries',case when p_work is not null then coalesce((select jsonb_agg(to_jsonb(d) order by d.position,d.format,d.id) from detail_page d),'[]'::jsonb) else '[]'::jsonb end)
where p_page between 1 and 100000 and length(coalesce(p_query,''))<=100 and length(coalesce(p_work,''))<=160 and p_kind in ('all','MANGA','LIGHT_NOVEL') and p_format in ('all','digital','print','free') and p_genre in ('all','action','adventure','comedy','drama','fantasy','horror','mystery','romance','sci-fi','slice-of-life')
$function$;
CREATE OR REPLACE FUNCTION public.reader_bookstore_genre(p_actor uuid, p_query text, p_kind text, p_format text, p_page integer, p_work text DEFAULT NULL::text, p_genre text DEFAULT 'all'::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
with eligible as (
 select v.work_id,w.title,upper(w.content_kind) as kind,e.edition_id id,v.volume_number as position,e.format,
 (e.item_net::bigint+e.unit_tax) price,e.shipping,(e.terms_ref like 'school-demo/%') demo,
 (e.format='digital' and e.continued_access and exists(select 1 from book_sales.orders o where o.edition_id=e.edition_id and o.reader_id=p_actor and o.unlocked_at is not null and o.access_revoked_at is null)) owned
 from book_sales.volumes v join book_sales.editions e using(volume_id) join manga_analytics.dim_work w on w.work_id=v.work_id
 where book_sales.reader(p_actor) and (p_work is null or v.work_id=p_work) and now()>=e.sale_from and now()<e.sale_until and e.paused_at is null and book_sales.ready(e)
 union all
 select l.work_key,w.title,upper(w.content_kind),l.id,l.unit_position,'free',null::bigint,0,false,false
 from customer_catalog.listings l join manga_analytics.dim_work w on w.work_id=l.work_key
 where book_sales.reader(p_actor) and (p_work is null or l.work_key=p_work) and l.visible_from<=now() and (l.visible_until is null or l.visible_until>now()) and (l.withdrawn_at is null or l.withdrawn_at>now())
 and not exists(select 1 from book_sales.edition_chapters c where c.listing_id=l.id)
 and exists(select 1 from public.reader_free_page_internal(p_actor,l.id,1))
), matching as (
 select * from eligible where (p_work is not null or (strpos(lower(title),lower(trim(coalesce(p_query,''))))>0 and (p_kind='all' or kind=p_kind) and (p_format='all' or format=p_format) and (p_genre='all' or exists(select 1 from manga_analytics.work_genres g where g.work_id=eligible.work_id and g.genre=p_genre))))
), grouped as (
 select work_id,title,kind,count(distinct position) filter(where format<>'free') volume_count,
 count(*) filter(where format='free') free_count, array_agg(distinct format order by format) formats,min(price) min_price,max(price) max_price,
 bool_or(owned) owned,bool_and(demo) demo,
 array(select g.genre from manga_analytics.work_genres g where g.work_id=matching.work_id order by g.genre) genres
 from matching group by work_id,title,kind
), title_page as (
 select * from grouped order by lower(title),work_id limit 25 offset ((greatest(1,least(p_page,100000))-1)*24)
), detail_page as (
 select m.*,case when m.owned then (select c.listing_id from book_sales.edition_chapters c where c.edition_id=m.id and exists(select 1 from public.reader_page(p_actor,c.listing_id,1)) order by c.position limit 1) else null end read_id
 from matching m where p_work is not null order by position,format,id limit 25 offset ((greatest(1,least(p_page,100000))-1)*24)
)
select jsonb_build_object('titles',case when p_work is null then coalesce((select jsonb_agg(to_jsonb(t) order by lower(t.title),t.work_id) from title_page t),'[]'::jsonb) else '[]'::jsonb end,
 'title',case when p_work is not null then (select to_jsonb(g) from grouped g limit 1) end,
 'entries',case when p_work is not null then coalesce((select jsonb_agg(to_jsonb(d) order by d.position,d.format,d.id) from detail_page d),'[]'::jsonb) else '[]'::jsonb end)
where book_sales.reader(p_actor) and p_page between 1 and 100000 and length(coalesce(p_query,''))<=100 and length(coalesce(p_work,''))<=160 and p_kind in ('all','MANGA','LIGHT_NOVEL') and p_format in ('all','digital','print','free') and p_genre in ('all','action','adventure','comedy','drama','fantasy','horror','mystery','romance','sci-fi','slice-of-life')
$function$;

revoke all on function public.public_bookstore_genre(text,text,text,integer,text,text) from public,anon,authenticated;
revoke all on function public.reader_bookstore_genre(uuid,text,text,text,integer,text,text) from public,anon,authenticated;
grant execute on function public.public_bookstore_genre(text,text,text,integer,text,text),public.reader_bookstore_genre(uuid,text,text,text,integer,text,text) to service_role;
