alter function public.author_draft_workspace(uuid,uuid,integer,integer,integer) security definer;
alter function public.author_draft_save(uuid,uuid,integer,integer,integer,integer,text,text,text,text,text) security definer;
alter function public.author_draft_transfer(uuid,uuid,uuid,integer,integer,integer,text,text) security definer;
-- Service-only entry points: browser sessions cannot pass arbitrary actors. Each entry checks the verified owner, current title and allowed state.
revoke all on function public.author_draft_workspace(uuid,uuid,integer,integer,integer),public.author_draft_save(uuid,uuid,integer,integer,integer,integer,text,text,text,text,text),public.author_draft_transfer(uuid,uuid,uuid,integer,integer,integer,text,text) from public,anon,authenticated;
grant execute on function public.author_draft_workspace(uuid,uuid,integer,integer,integer),public.author_draft_save(uuid,uuid,integer,integer,integer,integer,text,text,text,text,text),public.author_draft_transfer(uuid,uuid,uuid,integer,integer,integer,text,text) to service_role;
