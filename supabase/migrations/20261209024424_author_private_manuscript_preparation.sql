create table supply_work.author_draft_page(
 item_id uuid not null references supply_work.items(id),
 kind text not null check(kind in ('MANGA','LIGHT_NOVEL')),
 volume_no integer not null check(volume_no between 1 and 10000),
 chapter_no integer not null check(chapter_no between 1 and 100),
 page_no integer not null check(page_no between 1 and 1000),
 body text, image_key text, checksum text not null check(checksum ~ '^[0-9a-f]{64}$'),
 saved_at timestamptz not null default now(),
 primary key(item_id,kind,volume_no,chapter_no,page_no),
 check((kind='MANGA' and body is null and image_key is not null and image_key ~ ('^author-drafts/'||item_id::text||'/[a-f0-9-]{36}\\.webp$')) or
 (kind='LIGHT_NOVEL' and image_key is null and body is not null and length(btrim(body)) between 1 and 50000 and checksum=encode(sha256(convert_to(body,'UTF8')),'hex')))
);
alter table supply_work.author_draft_page enable row level security;
revoke all on supply_work.author_draft_page from public,anon,authenticated,service_role;

create function supply_work.author_draft_kind(p_actor uuid,p_item uuid) returns text language sql stable set search_path='' as $$
 select case when v.fields->>'content_kind'='MANGA' and v.fields->>'format'='pages' then 'MANGA'
 when v.fields->>'content_kind'='LIGHT_NOVEL' and v.fields->>'format'='text' then 'LIGHT_NOVEL' end
 from supply_work.items i join supply_work.revisions v on v.item_id=i.id and v.revision=i.head
 join public.supplier_applications a on a.id=i.application_id and a.user_id=i.owner_id
 join auth.users u on u.id=i.owner_id
 where i.id=p_item and i.owner_id=p_actor and i.supplier_role='creator' and supply_work.active_role(p_actor)='creator'
 and a.status='verified' and u.email_confirmed_at is not null
$$;
revoke all on function supply_work.author_draft_kind(uuid,uuid) from public,anon,authenticated,service_role;

create function public.author_draft_workspace(p_actor uuid,p_item uuid,p_volume integer,p_chapter integer,p_page integer) returns jsonb language plpgsql stable set search_path='' as $$
declare k text; h integer; st text; result jsonb;
begin
 k:=supply_work.author_draft_kind(p_actor,p_item);
 if k is null or p_volume is null or p_chapter is null or p_page is null or p_volume not between 1 and 10000 or p_chapter not between 1 and 100 or p_page not between 1 and 1000 then return null;end if;
 select i.head,v.state into h,st from supply_work.items i join supply_work.revisions v on v.item_id=i.id and v.revision=i.head where i.id=p_item;
 select jsonb_build_object('kind',k,'head',h,'editable',st='draft',
 'outline',coalesce((select jsonb_agg(to_jsonb(x) order by x.volume,x.chapter) from (select volume_no volume,chapter_no chapter,count(*) saved,max(page_no) last_page from supply_work.author_draft_page where item_id=p_item and kind=k group by 1,2)x),'[]'::jsonb),
 'pages',coalesce((select jsonb_agg(page_no order by page_no) from supply_work.author_draft_page where item_id=p_item and kind=k and volume_no=p_volume and chapter_no=p_chapter),'[]'::jsonb),
 'selected',(select jsonb_build_object('body',body,'image',image_key,'checksum',checksum) from supply_work.author_draft_page where item_id=p_item and kind=k and volume_no=p_volume and chapter_no=p_chapter and page_no=p_page))
 into result;
 return result;
end $$;
revoke all on function public.author_draft_workspace(uuid,uuid,integer,integer,integer) from public,anon,authenticated;
grant execute on function public.author_draft_workspace(uuid,uuid,integer,integer,integer) to service_role;

create function public.author_draft_save(p_actor uuid,p_item uuid,p_head integer,p_volume integer,p_chapter integer,p_page integer,p_op text,p_body text,p_image text,p_checksum text,p_expected text) returns jsonb language plpgsql set search_path='' as $$
declare k text; src supply_work.items; old supply_work.author_draft_page;
begin
 if p_op is null or p_op not in ('save','remove') or p_volume is null or p_chapter is null or p_page is null or p_volume not between 1 and 10000 or p_chapter not between 1 and 100 or p_page not between 1 and 1000 then return jsonb_build_object('result','invalid');end if;
 select * into src from supply_work.items where id=p_item and owner_id=p_actor for update;
 k:=supply_work.author_draft_kind(p_actor,p_item);
 if k is null or src.head is distinct from p_head or not exists(select 1 from supply_work.revisions where item_id=p_item and revision=src.head and state='draft') then return jsonb_build_object('result','locked');end if;
 select * into old from supply_work.author_draft_page where item_id=p_item and kind=k and volume_no=p_volume and chapter_no=p_chapter and page_no=p_page;
 if old.checksum is distinct from p_expected then return jsonb_build_object('result','changed');end if;
 if p_op='remove' then
  if old.item_id is null then return jsonb_build_object('result','changed');end if;
  delete from supply_work.author_draft_page where item_id=p_item and kind=k and volume_no=p_volume and chapter_no=p_chapter and page_no=p_page;
 else
  if p_checksum is null or p_checksum !~ '^[0-9a-f]{64}$' then return jsonb_build_object('result','invalid');end if;
  if old.item_id is null and (select count(*) from supply_work.author_draft_page where item_id=p_item)>=10000 then return jsonb_build_object('result','limit');end if;
  if k='MANGA' and (p_body is not null or p_image is null or p_image !~ ('^author-drafts/'||p_item::text||'/[a-f0-9-]{36}\\.webp$') or not exists(select 1 from storage.objects where bucket_id='reading-pages' and name=p_image)) then return jsonb_build_object('result','invalid');end if;
  if k='LIGHT_NOVEL' and (p_image is not null or p_body is null or length(btrim(p_body)) not between 1 and 50000 or p_checksum<>encode(sha256(convert_to(p_body,'UTF8')),'hex')) then return jsonb_build_object('result','invalid');end if;
  insert into supply_work.author_draft_page(item_id,kind,volume_no,chapter_no,page_no,body,image_key,checksum) values(p_item,k,p_volume,p_chapter,p_page,p_body,p_image,p_checksum)
  on conflict(item_id,kind,volume_no,chapter_no,page_no) do update set body=excluded.body,image_key=excluded.image_key,checksum=excluded.checksum,saved_at=now();
 end if;
 return jsonb_build_object('result','saved','old_image',old.image_key);
end $$;
revoke all on function public.author_draft_save(uuid,uuid,integer,integer,integer,integer,text,text,text,text,text) from public,anon,authenticated;
grant execute on function public.author_draft_save(uuid,uuid,integer,integer,integer,integer,text,text,text,text,text) to service_role;

create function public.author_draft_delivery_outline(p_item uuid,p_revision integer) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid; k text;
begin
 actor:=commercial_work.admin();
 select supply_work.author_draft_kind(i.owner_id,i.id) into k from supply_work.items i join supply_work.revisions v on v.item_id=i.id and v.revision=i.head where i.id=p_item and i.head=p_revision and i.supplier_role='creator' and v.state='submitted';
 if k is null then return '[]'::jsonb;end if;
 return coalesce((select jsonb_agg(to_jsonb(x) order by x.volume,x.chapter) from (select volume_no volume,chapter_no chapter,count(*) saved,max(page_no) last_page from supply_work.author_draft_page where item_id=p_item and kind=k group by 1,2)x),'[]'::jsonb);
end $$;
revoke all on function public.author_draft_delivery_outline(uuid,integer) from public,anon,service_role;
grant execute on function public.author_draft_delivery_outline(uuid,integer) to authenticated;

create function public.author_draft_transfer(p_actor uuid,p_item uuid,p_delivery uuid,p_volume integer,p_chapter integer,p_page integer,p_checksum text,p_image text) returns boolean language plpgsql set search_path='' as $$
declare k text; src supply_work.items; permit record; draft supply_work.author_draft_page;
begin
 select * into src from supply_work.items where id=p_item and owner_id=p_actor for share;
 k:=supply_work.author_draft_kind(p_actor,p_item);
 if k is null then return false;end if;
 select * into permit from public.supplier_chapter_deliveries(p_actor,p_item) where id=p_delivery and unit_position=p_chapter and kind=k and p_page between 1 and page_count;
 if not found or not exists(select 1 from book_sales.digital_delivery_plan where item_id=p_item and revision=src.head and volume_number=p_volume and approval_id is null and revoked_at is null and expires_at>now()) then return false;end if;
 select * into draft from supply_work.author_draft_page where item_id=p_item and kind=k and volume_no=p_volume and chapter_no=p_chapter and page_no=p_page and checksum=p_checksum;
 if not found then return false;end if;
 if k='MANGA' and (p_image is null or not exists(select 1 from storage.objects where bucket_id='reading-pages' and name=p_image)) then return false;end if;
 return public.supplier_stage_page(p_actor,p_item,p_delivery,p_page,draft.body,p_image,draft.checksum);
end $$;
revoke all on function public.author_draft_transfer(uuid,uuid,uuid,integer,integer,integer,text,text) from public,anon,authenticated;
grant execute on function public.author_draft_transfer(uuid,uuid,uuid,integer,integer,integer,text,text) to service_role;

CREATE OR REPLACE FUNCTION public.supplier_work_save(p_actor uuid, p_item uuid, p_expected integer, p_intent text, p_title text, p_fields jsonb, p_invitation uuid)
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  role_name text;
  application public.supplier_applications;
  item supply_work.items;
  past supply_work.revisions;
  qualification uuid;
  identity_key text;
  target_state text;
begin
  if p_actor is null or p_item is null or p_expected is null or p_expected not between 0 and 2147483646
    or p_intent is null or p_intent not in ('draft', 'submit')
    or p_title is null or char_length(btrim(p_title)) not between 2 and 160 then return 'invalid'; end if;
  -- Lock and recheck current account and application while changing the owned item.
  perform 1 from public.portal_accounts where user_id = p_actor for share;
  perform 1 from public.supplier_relationships where user_id = p_actor for share;
  role_name := supply_work.active_role(p_actor);
  if role_name is null then return 'denied'; end if;
  select * into application from public.supplier_applications where user_id = p_actor for share;
  if not found or application.status in ('rejected', 'suspended') or (role_name='creator' and application.status<>'verified') then return 'application'; end if;
  if not supply_work.check_fields(role_name, p_fields, p_intent = 'submit') then return 'invalid'; end if;
  target_state := case p_intent when 'submit' then 'submitted' else 'draft' end;

  select * into item from supply_work.items where id = p_item for update;
  if found then
    if item.owner_id <> p_actor or item.supplier_role <> role_name or item.application_id <> application.id
      or item.invitation_id is distinct from p_invitation then return 'denied'; end if;
    select * into past from supply_work.revisions where item_id = p_item and revision = item.head;
    if item.head = p_expected + 1 and past.state = target_state and past.title = btrim(p_title) and past.fields = p_fields then
      return 'saved';
    end if;
    if item.head <> p_expected then return 'changed'; end if;
  elsif p_expected <> 0 then return 'changed';
  end if;

  if p_intent = 'submit' or role_name in ('prime_producer', 'manufacturer') then
    if role_name <> 'creator' then
      select q.id into qualification from supply_work.qualifications q
      where q.application_id = application.id and q.owner_id = p_actor and q.supplier_role = role_name
        and q.application_revision = application.updated_at and application.status = 'verified'
        and q.revoked_at is null for share;
      if qualification is null then return 'qualification'; end if;
    end if;
  end if;
  if role_name in ('prime_producer', 'manufacturer') then
    if not exists (
      select 1 from supply_work.invitations i where i.id = p_invitation and i.qualification_id = qualification
        and i.revoked_at is null and i.starts_at <= statement_timestamp() and i.expires_at > statement_timestamp()
        and (role_name <> 'manufacturer' or nullif(btrim(i.rights_ref), '') is not null)
      for share
    ) then return 'invitation'; end if;
  elsif p_invitation is not null then return 'invalid';
  end if;

  if p_intent = 'submit' then
    if role_name in ('publisher','licensor') then
      identity_key := jsonb_build_array(p_fields->>'namespace', p_fields->>'external_id',
        case when role_name = 'licensor' then p_fields->>'season' end)::text;
    elsif role_name = 'wholesaler' then
      identity_key := p_fields->>'external_id';
      if p_fields->>'valid_until' <= ((statement_timestamp() at time zone 'Asia/Manila')::date)::text then return 'invalid'; end if;
    end if;
    if item.external_key is not null and item.external_key is distinct from identity_key then return 'identity'; end if;
    if role_name = 'publisher' and exists (
      select 1 from supply_work.revisions r where r.item_id = p_item and r.state = 'submitted'
        and r.fields->>'batch_id' = p_fields->>'batch_id' and r.fields->>'source_row' = p_fields->>'source_row'
        and r.fields->>'source_revision' = p_fields->>'source_revision'
    ) then return 'duplicate'; end if;
  end if;

  if item.id is null then
    insert into supply_work.items(id, owner_id, application_id, supplier_role, invitation_id)
      values (p_item, p_actor, application.id, role_name, p_invitation);
  end if;
  insert into supply_work.revisions(item_id, revision, state, title, fields, application_revision, qualification_id)
    values (p_item, p_expected + 1, target_state, btrim(p_title), p_fields, application.updated_at, qualification);
  update supply_work.items set head = p_expected + 1, external_key = coalesce(external_key, identity_key),
    updated_at = statement_timestamp() where id = p_item;
  return 'saved';
exception when unique_violation then
  -- A retry that raced the initial insert has the same immutable receipt.
  if exists (select 1 from supply_work.items i join supply_work.revisions r on r.item_id = i.id
    where i.id = p_item and i.owner_id = p_actor and i.supplier_role = role_name
      and i.invitation_id is not distinct from p_invitation and r.revision = p_expected + 1
      and r.state = target_state and r.title = btrim(p_title) and r.fields = p_fields) then return 'saved'; end if;
  return 'duplicate';
end
$function$
;
