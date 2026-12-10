create function public.reader_library_workspace(p_actor uuid,p_state text,p_page integer)
returns jsonb language sql stable security definer set search_path to '' as $$
with owned as (
 select distinct e.edition_id,v.title,v.volume_number,w.content_kind kind,e.continued_access,(e.terms_ref like 'school-demo/%') demo
 from book_sales.orders o join book_sales.editions e using(edition_id)
 join book_sales.volumes v using(volume_id) join manga_analytics.dim_work w on w.work_id=v.work_id
 where book_sales.reader(p_actor) and o.reader_id=p_actor and e.format='digital' and o.unlocked_at is not null and o.access_revoked_at is null
), shelf as (
 select o.*,coalesce(ch.chapters,'[]'::jsonb) chapters,coalesce(ch.total,0) chapter_count,
 coalesce(ch.finished,0) completed_count,
 case when not o.continued_access or coalesce(ch.available,0)=0 then 'unavailable'
 when ch.finished=ch.total and ch.total>0 then 'completed'
 when ch.started>0 then 'in_progress' else 'not_started' end state
 from owned o left join lateral (
 select jsonb_agg(jsonb_build_object('id',c.listing_id,'position',c.position,'available',r.available,'checkpoint',r.checkpoint,'started_at',a.started_at) order by c.position) chapters,
 count(*) total,count(*) filter(where r.available) available,
 count(*) filter(where r.available and r.checkpoint->>'completed'='true') finished,
 count(*) filter(where r.available and r.checkpoint is not null) started
 from book_sales.edition_chapters c
 cross join lateral (select o.continued_access and exists(select 1 from public.reader_page(p_actor,c.listing_id,1)) available,case when o.continued_access then public.reader_resume(p_actor,c.listing_id) end checkpoint) r
 left join customer_catalog.reading_attempts a on a.attempt_id=(r.checkpoint->>'attempt')::uuid and a.reader_id=p_actor
 where c.edition_id=o.edition_id
 ) ch on true
), visible as (
 select * from shelf where p_state='all' or state=p_state
 order by case state when 'in_progress' then 0 when 'not_started' then 1 when 'completed' then 2 else 3 end,lower(title),volume_number,edition_id
 limit 25 offset ((greatest(1,least(p_page,100000))-1)*24)
)
select jsonb_build_object('entries',coalesce((select jsonb_agg(to_jsonb(v) order by case v.state when 'in_progress' then 0 when 'not_started' then 1 when 'completed' then 2 else 3 end,lower(v.title),v.volume_number,v.edition_id) from visible v),'[]'::jsonb),
 'counts',jsonb_build_object('all',(select count(*) from shelf),'in_progress',(select count(*) from shelf where state='in_progress'),'not_started',(select count(*) from shelf where state='not_started'),'completed',(select count(*) from shelf where state='completed'),'unavailable',(select count(*) from shelf where state='unavailable')))
where book_sales.reader(p_actor) and p_state in ('all','in_progress','not_started','completed','unavailable') and p_page between 1 and 100000
$$;
revoke all on function public.reader_library_workspace(uuid,text,integer) from public,anon,authenticated,service_role;
grant execute on function public.reader_library_workspace(uuid,text,integer) to service_role;
