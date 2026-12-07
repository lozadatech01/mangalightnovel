create function public.reader_resume(p_actor uuid,p_listing uuid) returns jsonb language sql stable security definer set search_path='' as $$
select jsonb_build_object('attempt',a.attempt_id,'page',a.last_page,'total',p.page_count,'completed',a.completed_at is not null)
from public.reader_page(p_actor,p_listing,1) p join customer_catalog.reading_attempts a on a.reader_id=p_actor and a.release_version_id=p.release_id
where a.retain_until>statement_timestamp() and a.last_page between 1 and p.page_count
order by a.started_at desc,a.attempt_id desc limit 1
$$;
revoke all on function public.reader_resume(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.reader_resume(uuid,uuid) to service_role;;
