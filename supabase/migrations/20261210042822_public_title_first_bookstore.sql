CREATE OR REPLACE FUNCTION public.public_bookstore(p_query text, p_kind text, p_format text, p_page integer, p_work text DEFAULT NULL::text)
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
 select * from eligible where (p_work is not null or (strpos(lower(title),lower(trim(coalesce(p_query,''))))>0 and (p_kind='all' or kind=p_kind) and (p_format='all' or format=p_format)))
), grouped as (
 select work_id,title,kind,count(distinct position) filter(where format<>'free') volume_count,
 count(*) filter(where format='free') free_count, array_agg(distinct format order by format) formats,min(price) min_price,
 bool_or(owned) owned,bool_and(demo) demo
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
where p_page between 1 and 100000 and length(coalesce(p_query,''))<=100 and length(coalesce(p_work,''))<=160 and p_kind in ('all','MANGA','LIGHT_NOVEL') and p_format in ('all','digital','print','free')
$function$
;
revoke all on function public.public_bookstore(text,text,text,integer,text) from public,anon,authenticated,service_role;
grant execute on function public.public_bookstore(text,text,text,integer,text) to service_role;
