-- Normal-flow digital delivery and independent release. Reuses existing dimensions,
-- grants, manifest writer and atomic publication. No authority or data is seeded.
create or replace function commercial_work.qualified_title(p_item uuid,p_revision integer) returns boolean
language sql stable security invoker set search_path='' as $$
select exists(select 1 from supply_work.items i
 join supply_work.revisions r on r.item_id=i.id and r.revision=i.head
 join public.supplier_applications a on a.id=i.application_id and a.user_id=i.owner_id
 where i.id=p_item and i.head=p_revision and i.supplier_role in ('creator','publisher')
 and r.state='submitted' and supply_work.active_role(i.owner_id)=i.supplier_role
 and a.status='verified' and a.reviewed_at is not null
 and (i.supplier_role='creator' or exists(select 1 from supply_work.qualifications q
 where q.id=r.qualification_id and q.application_id=a.id and q.owner_id=i.owner_id and q.supplier_role=i.supplier_role
 and q.revoked_at is null and q.application_revision=a.updated_at))
 and r.fields->>'content_kind' in ('MANGA','LIGHT_NOVEL'))
$$;
revoke all on function commercial_work.qualified_title(uuid,integer) from public,anon,authenticated,service_role;

create table book_sales.digital_delivery_plan(
 item_id uuid not null, revision integer not null,
 work_id text not null references manga_analytics.dim_work,
 dimension_edition text not null unique references manga_analytics.dim_edition,
 volume_number integer not null check(volume_number between 1 and 10000),
 source_fingerprint text not null check(source_fingerprint ~ '^[a-f0-9]{64}
 opened_by uuid not null references auth.users, permission_ref text not null check(length(btrim(permission_ref)) between 1 and 300),
 expires_at timestamptz not null, opened_at timestamptz not null default statement_timestamp(),
 revoked_at timestamptz, revoked_by uuid references auth.users,
 approval_id uuid unique references book_sales.release_approvals,
 reviewed_by uuid references auth.users, reviewed_at timestamptz,
 primary key(item_id,revision), foreign key(item_id,revision) references supply_work.revisions,
 check((approval_id is null)=(reviewed_by is null) and (approval_id is null)=(reviewed_at is null)),
 check(expires_at>opened_at),check((revoked_at is null)=(revoked_by is null))
);
alter table book_sales.digital_delivery_plan enable row level security;
revoke all on book_sales.digital_delivery_plan from public,anon,authenticated,service_role;

-- Bind the verified application revision and publisher qualification (if required).
-- Creators intentionally enter title review without a separate qualification.
create function book_sales.digital_source_fingerprint(p_item uuid,p_revision integer) returns text
language sql stable security invoker set search_path='' set timezone='UTC' as $$
 select encode(sha256(convert_to(jsonb_build_array(i.id,r.revision,i.owner_id,i.supplier_role,a.id,a.updated_at,
 case when i.supplier_role='publisher' then r.qualification_id else null end)::text,'UTF8')),'hex')
 from supply_work.items i join supply_work.revisions r on r.item_id=i.id and r.revision=i.head
 join public.supplier_applications a on a.id=i.application_id and a.user_id=i.owner_id
 where i.id=p_item and i.head=p_revision and commercial_work.qualified_title(p_item,p_revision)
$$;
create function book_sales.digital_lock_source(p_item uuid,p_revision integer) returns text
language plpgsql security invoker set search_path='' as $$
declare src supply_work.items; fingerprint text; qid uuid;
begin
 select * into strict src from supply_work.items where id=p_item;
 perform 1 from public.portal_accounts where user_id=src.owner_id for share;
 perform 1 from public.supplier_relationships where user_id=src.owner_id for share;
 perform 1 from public.supplier_applications where id=src.application_id for share;
 perform 1 from supply_work.items where id=p_item for update;
 fingerprint:=book_sales.digital_source_fingerprint(p_item,p_revision);
 if fingerprint is null then raise exception 'Current verified supplier required';end if;
 if src.supplier_role='publisher' then
  select qualification_id into strict qid from supply_work.revisions where item_id=p_item and revision=p_revision;
  perform 1 from supply_work.qualifications where id=qid and revoked_at is null for share;
  if not found then raise exception 'Qualification changed';end if;
 end if;
 if book_sales.digital_source_fingerprint(p_item,p_revision) is distinct from fingerprint then raise exception 'Supplier eligibility changed';end if;
 return fingerprint;
end $$;

create function public.book_open_digital_delivery(p_item uuid,p_revision integer,p_volume integer,p_work text,p_pages integer[],p_permission text,p_until timestamptz)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid; qid text; src supply_work.items; v supply_work.revisions; w text; ed text; u text; n integer; d uuid; lang text; fmt text;
begin
 actor:=commercial_work.admin();
 perform 1 from commercial_work.delegation where user_id=actor and scope='rights' for share;
 if not commercial_work.allowed(actor,'rights') then raise insufficient_privilege;end if;
 if p_volume is null or p_volume not between 1 and 10000 or p_pages is null or array_ndims(p_pages) is distinct from 1
 or cardinality(p_pages) not between 1 and 100 or exists(select 1 from unnest(p_pages) x where x is null or x not between 1 and 1000)
 or (select sum(x) from unnest(p_pages) x)>10000
 or length(btrim(coalesce(p_permission,''))) not between 1 and 300
 or p_until is null or p_until<=now() or p_until>now()+interval '30 days' then raise exception 'Invalid delivery scope';end if;
 qid:=book_sales.digital_lock_source(p_item,p_revision);
 select * into strict src from supply_work.items where id=p_item;
 select * into strict v from supply_work.revisions where item_id=p_item and revision=p_revision;
 if src.owner_id=actor then raise insufficient_privilege;end if;
 if src.supplier_role='creator' and v.fields->'requested_scope'->>'territory' is distinct from 'WORLD' then raise exception 'Worldwide submission required for this route';end if;
 lang:=btrim(v.fields->>'language');
 fmt:=case v.fields->>'content_kind' when 'MANGA' then 'pages' when 'LIGHT_NOVEL' then 'text' end;
 if lang is null or length(lang) not between 1 and 48 or fmt is null
 or lower(btrim(coalesce(v.fields->>'format',''))) not in (fmt,case when fmt='pages' then 'page images' else 'text' end)
 then raise exception 'Only supported page image or text delivery is available';end if;
 if exists(select 1 from supply_work.chapter_deliveries where item_id=p_item and revision=p_revision)
 or exists(select 1 from book_sales.digital_delivery_plan where item_id=p_item and revision=p_revision) then raise exception 'Delivery plan already exists';end if;
 w:=coalesce(nullif(btrim(p_work),''),'print/'||p_item::text);
 perform pg_advisory_xact_lock(hashtextextended(lower(v.title)||'/'||(v.fields->>'content_kind'),76122));
 if nullif(btrim(p_work),'') is null then
  if exists(select 1 from manga_analytics.dim_work where lower(title)=lower(v.title) and content_kind=v.fields->>'content_kind' and work_id<>w) then raise exception 'Existing work requires explicit mapping';end if;
  insert into manga_analytics.dim_work(work_id,title,content_kind) values(w,v.title,v.fields->>'content_kind') on conflict(work_id) do nothing;
 end if;
 if not exists(select 1 from manga_analytics.dim_work where work_id=w and title=v.title and content_kind=v.fields->>'content_kind') then raise exception 'Exact work mapping required';end if;
 perform pg_advisory_xact_lock(hashtextextended(w||'/'||p_volume,76121));
 if exists(select 1 from book_sales.volumes b join book_sales.editions e using(volume_id) where b.work_id=w and b.volume_number=p_volume and e.format='digital')
 or exists(select 1 from book_sales.digital_delivery_plan where work_id=w and volume_number=p_volume and expires_at>now() and revoked_at is null)
 then raise exception 'Volume already has a digital edition or active plan';end if;
 ed:='digital/'||p_item||'/'||p_revision;
 insert into manga_analytics.dim_edition(edition_id,work_id,language_code,format_code) values(ed,w,lang,fmt);
 insert into book_sales.digital_delivery_plan(item_id,revision,work_id,dimension_edition,volume_number,source_fingerprint,opened_by,permission_ref,expires_at)
 values(p_item,p_revision,w,ed,p_volume,qid,actor,btrim(p_permission),p_until);
 for n in 1..cardinality(p_pages) loop
  u:=ed||'/'||n;
  insert into manga_analytics.dim_reading_unit(reading_unit_id,edition_id,unit_position) values(u,ed,n);
  insert into manga_analytics.dim_release(release_version_id,reading_unit_id) values(u||'/1',u);
  insert into supply_work.chapter_deliveries(item_id,revision,release_version_id,submission_permission_ref,expires_at,page_count)
    values(p_item,p_revision,u||'/1',btrim(p_permission),p_until,p_pages[array_lower(p_pages,1)+n-1]) returning id into d;
 end loop;
 return d;
end $$;

create function book_sales.digital_manifest(p_item uuid,p_revision integer) returns jsonb
language sql stable security invoker set search_path='' as $$
 select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'position',r.unit_position,'expected',d.page_count,
 'received',coalesce(m.pages,0),'digest',m.digest,'valid',d.revoked_at is null and d.expires_at>now() and d.listing_id is null
 and coalesce(m.pages,0)=d.page_count and not exists(select 1 from supply_work.chapter_assets a where a.delivery_id=d.id and a.page_no not between 1 and d.page_count)) order by r.unit_position),'[]'::jsonb)
 from book_sales.digital_delivery_plan p join supply_work.chapter_deliveries d on d.item_id=p.item_id and d.revision=p.revision
 join manga_analytics.dim_reading_unit_release r on r.release_version_id=d.release_version_id and r.edition_id=p.dimension_edition
 left join supply_work.chapter_manifests m on m.delivery_id=d.id
 where p.item_id=p_item and p.revision=p_revision
$$;

create function public.book_digital_workflow(p_item uuid,p_revision integer) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare actor uuid; p book_sales.digital_delivery_plan; qid text; m jsonb; ready boolean; is_rights boolean; is_finance boolean;
begin
 actor:=commercial_work.admin();qid:=book_sales.digital_source_fingerprint(p_item,p_revision);
 is_rights:=commercial_work.allowed(actor,'rights');is_finance:=commercial_work.allowed(actor,'finance');
 select * into p from book_sales.digital_delivery_plan where item_id=p_item and revision=p_revision;
 m:=book_sales.digital_manifest(p_item,p_revision);
 ready:=p.item_id is not null and p.revoked_at is null and p.expires_at>now() and qid is not null and qid=p.source_fingerprint and jsonb_array_length(m)>0
 and not exists(select 1 from jsonb_array_elements(m) x where x->>'valid' is distinct from 'true');
 return jsonb_build_object('qualified',qid is not null,'can_open',is_rights and qid is not null and p.item_id is null
 and not exists(select 1 from supply_work.chapter_deliveries where item_id=p_item and revision=p_revision),
 'plan',case when p.item_id is not null then jsonb_build_object('work',p.work_id,'volume',p.volume_number,'expires',p.expires_at,
 'approval',p.approval_id,'permission',p.permission_ref,'reviewed_at',p.reviewed_at,'revoked_at',p.revoked_at) end,
 'can_revoke',is_rights and p.item_id is not null and p.revoked_at is null and not exists(select 1 from book_sales.release_approvals a where a.id=p.approval_id and a.edition_id is not null),
 'chapters',m,'manifest_digest',encode(sha256(convert_to(m::text,'UTF8')),'hex'),'ready',coalesce(ready,false),
 'can_review',coalesce(ready,false) and p.approval_id is null and is_rights and is_finance,
 'publishers',case when is_rights and is_finance then coalesce((select jsonb_agg(jsonb_build_object('id',a.user_id,'label',a.email) order by a.email)
 from (select s.user_id,u.email from public.staff_roles s join auth.users u on u.id=s.user_id
 where s.role='dept_admin' and s.user_id<>actor and u.email_confirmed_at is not null and u.email is not null order by u.email limit 50) a),'[]'::jsonb) else '[]'::jsonb end);
end $$;

create function public.book_review_digital_delivery(p_item uuid,p_revision integer,p_publisher uuid,p_manifest text,p_net integer,p_tax integer,p_rights text,p_terms text,p_editorial text,p_finance text,p_publication text,p_from timestamptz,p_until timestamptz)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid; qid text; p book_sales.digital_delivery_plan; v supply_work.revisions; m jsonb; chapters jsonb; a uuid; cap timestamptz;
begin
 actor:=commercial_work.admin();
 perform 1 from commercial_work.delegation where user_id=actor and scope in ('rights','finance') order by scope for share;
 if not commercial_work.allowed(actor,'rights') or not commercial_work.allowed(actor,'finance') or p_publisher is null or p_publisher=actor
 or not exists(select 1 from public.staff_roles s join auth.users u on u.id=s.user_id where s.user_id=p_publisher and s.role='dept_admin' and u.email_confirmed_at is not null for share of s)
 then raise insufficient_privilege;end if;
 qid:=book_sales.digital_lock_source(p_item,p_revision);
 select * into strict p from book_sales.digital_delivery_plan where item_id=p_item and revision=p_revision for update;
 select * into strict v from supply_work.revisions where item_id=p_item and revision=p_revision;
 if p.approval_id is not null or p.revoked_at is not null or p.expires_at<=now() or p.source_fingerprint is distinct from qid
 or p_net is null or p_net not between 1 and 100000000 or p_tax is null or p_tax not between 0 and 100000000
 or p_from is null or p_until is null or p_until<=greatest(now(),p_from) or p_until>now()+interval '366 days'
 or exists(select 1 from unnest(array[p_rights,p_terms,p_editorial,p_finance,p_publication]) r where length(btrim(coalesce(r,''))) not between 1 and 300)
 then raise exception 'Current complete review required';end if;
 -- No arbitrary scope extension for structured creator submissions.
 if jsonb_typeof(v.fields->'requested_scope')='object' and
 ((v.fields->'requested_scope'->>'territory') is distinct from 'WORLD'
 or (v.fields->'requested_scope' ? 'from' and (p_from at time zone 'Asia/Manila')::date<(v.fields->'requested_scope'->>'from')::date)
 or (v.fields->'requested_scope' ? 'until' and (p_until at time zone 'Asia/Manila')::date>(v.fields->'requested_scope'->>'until')::date))
 then raise exception 'Publication outside submitted scope';end if;
 m:=book_sales.digital_manifest(p_item,p_revision);
 if jsonb_array_length(m)=0 or exists(select 1 from jsonb_array_elements(m) x where x->>'valid' is distinct from 'true')
 or p_manifest is distinct from encode(sha256(convert_to(m::text,'UTF8')),'hex') then raise exception 'Delivery manifest changed or incomplete';end if;
 select jsonb_agg(jsonb_build_object('id',x->>'id','digest',x->>'digest') order by (x->>'position')::integer) into chapters from jsonb_array_elements(m) x;
 select least(p.expires_at,now()+interval '7 days',min(valid_until)) into cap from commercial_work.delegation where user_id=actor and scope in ('rights','finance');
 insert into book_sales.release_approvals(item_id,revision,publisher_id,work_id,volume_number,title,chapters,item_net,unit_tax,
 delegation_ref,terms_ref,rights_ref,editorial_ref,finance_ref,publication_ref,sale_from,sale_until,approved_until)
 values(p_item,p_revision,p_publisher,p.work_id,p.volume_number,v.title,chapters,p_net,p_tax,
 (select authority_ref from commercial_work.delegation where user_id=actor and scope='rights'),btrim(p_terms),btrim(p_rights),btrim(p_editorial),btrim(p_finance),btrim(p_publication),p_from,p_until,cap) returning id into a;
 update book_sales.digital_delivery_plan set approval_id=a,reviewed_by=actor,reviewed_at=statement_timestamp() where item_id=p_item and revision=p_revision;
 return a;
end $$;

-- The existing publication function consumes the approved manifest atomically.
-- For new UI approvals, recheck reviewer scope and exact current qualification
-- in the same transaction before accepting the publication receipt.
create function book_sales.digital_review_guard() returns trigger language plpgsql security invoker set search_path='' as $$
declare p book_sales.digital_delivery_plan;
begin
 if old.edition_id is null and new.edition_id is not null then
  select * into p from book_sales.digital_delivery_plan where approval_id=old.id;
  if found then
   perform 1 from commercial_work.delegation where user_id=p.reviewed_by and scope in ('rights','finance') order by scope for share;
   if p.reviewed_by=old.publisher_id or p.revoked_at is not null or p.expires_at<=now()
   or not commercial_work.allowed(p.reviewed_by,'rights') or not commercial_work.allowed(p.reviewed_by,'finance')
   or book_sales.digital_lock_source(p.item_id,p.revision) is distinct from p.source_fingerprint
   then raise exception 'Independent digital approval no longer current';end if;
  end if;
 end if;
 return new;
end $$;
create trigger digital_review_guard before update of edition_id on book_sales.release_approvals
for each row execute function book_sales.digital_review_guard();

revoke all on function book_sales.digital_source_fingerprint(uuid,integer),book_sales.digital_lock_source(uuid,integer),
 book_sales.digital_manifest(uuid,integer),book_sales.digital_review_guard() from public,anon,authenticated,service_role;
revoke all on function public.book_open_digital_delivery(uuid,integer,integer,text,integer[],text,timestamptz),
 public.book_digital_workflow(uuid,integer),
 public.book_review_digital_delivery(uuid,integer,uuid,text,integer,integer,text,text,text,text,text,timestamptz,timestamptz)
 from public,anon,authenticated,service_role;
grant execute on function public.book_open_digital_delivery(uuid,integer,integer,text,integer[],text,timestamptz),
 public.book_digital_workflow(uuid,integer),
 public.book_review_digital_delivery(uuid,integer,uuid,text,integer,integer,text,text,text,text,text,timestamptz,timestamptz) to authenticated;

-- Preserve historical evidence; a revoked or expired delivery requires a new submission revision.
create function public.book_revoke_digital_delivery(p_item uuid,p_revision integer) returns void
language plpgsql security definer set search_path='' as $$
declare actor uuid; p book_sales.digital_delivery_plan; approval book_sales.release_approvals;
begin
 actor:=commercial_work.admin();
 perform 1 from commercial_work.delegation where user_id=actor and scope='rights' for share;
 if not commercial_work.allowed(actor,'rights') then raise insufficient_privilege;end if;
 -- Lock an existing approval before the plan, matching the publication writer.
 select * into strict p from book_sales.digital_delivery_plan where item_id=p_item and revision=p_revision;
 if p.approval_id is not null then
  select * into strict approval from book_sales.release_approvals where id=p.approval_id for update;
  if approval.edition_id is not null then raise exception 'Published edition requires existing rights remedy';end if;
 end if;
 perform 1 from supply_work.items where id=p_item for update;
 select * into strict p from book_sales.digital_delivery_plan where item_id=p_item and revision=p_revision for update;
 if p.revoked_at is not null then return;end if;
 if p.approval_id is distinct from approval.id then raise exception 'Approval changed; refresh';end if;
 update book_sales.digital_delivery_plan set revoked_at=statement_timestamp(),revoked_by=actor where item_id=p_item and revision=p_revision;
 update supply_work.chapter_deliveries set revoked_at=statement_timestamp()
 where item_id=p_item and revision=p_revision and listing_id is null and revoked_at is null;
 update book_sales.release_approvals set revoked_at=statement_timestamp() where id=p.approval_id and edition_id is null and revoked_at is null;
end $$;
revoke all on function public.book_revoke_digital_delivery(uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.book_revoke_digital_delivery(uuid,integer) to authenticated;

-- The existing service-only upload API keeps its original owner/role/expiry checks.
-- New plans also require the same currently verified qualification and nonrevoked plan.
create or replace function public.supplier_chapter_deliveries(p_actor uuid,p_item uuid)
returns table(id uuid, unit_position integer, kind text, page_count integer, received integer[])
language sql stable security definer set search_path='' as $$
 select d.id,r.unit_position,r.content_kind,d.page_count,array(select a.page_no from supply_work.chapter_assets a where a.delivery_id=d.id order by a.page_no)
 from supply_work.chapter_deliveries d join supply_work.items i on i.id=d.item_id and i.head=d.revision
 join supply_work.revisions v on v.item_id=i.id and v.revision=i.head and v.state='submitted'
 join manga_analytics.dim_reading_unit_release r on r.release_version_id=d.release_version_id
 left join book_sales.digital_delivery_plan p on p.item_id=d.item_id and p.revision=d.revision
 where i.owner_id=p_actor and i.supplier_role=supply_work.active_role(p_actor) and i.id=p_item
 and d.expires_at>now() and d.revoked_at is null and d.listing_id is null
 and (p.item_id is null or (p.revoked_at is null and p.source_fingerprint=book_sales.digital_source_fingerprint(d.item_id,d.revision)))
 order by r.unit_position
$$;
revoke all on function public.supplier_chapter_deliveries(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.supplier_chapter_deliveries(uuid,uuid) to service_role;
),
 opened_by uuid not null references auth.users, permission_ref text not null check(length(btrim(permission_ref)) between 1 and 300),
 expires_at timestamptz not null, opened_at timestamptz not null default statement_timestamp(),
 revoked_at timestamptz, revoked_by uuid references auth.users,
 approval_id uuid unique references book_sales.release_approvals,
 reviewed_by uuid references auth.users, reviewed_at timestamptz,
 primary key(item_id,revision), foreign key(item_id,revision) references supply_work.revisions,
 check((approval_id is null)=(reviewed_by is null) and (approval_id is null)=(reviewed_at is null)),
 check(expires_at>opened_at),check((revoked_at is null)=(revoked_by is null))
);
alter table book_sales.digital_delivery_plan enable row level security;
revoke all on book_sales.digital_delivery_plan from public,anon,authenticated,service_role;

create function book_sales.digital_source_fingerprint(p_item uuid,p_revision integer) returns uuid
language sql stable security invoker set search_path='' as $$
 select q.id from supply_work.items i join supply_work.revisions r on r.item_id=i.id and r.revision=i.head
 join public.supplier_applications a on a.id=i.application_id
 join supply_work.qualifications q on q.application_id=a.id and q.owner_id=i.owner_id and q.supplier_role=i.supplier_role
 where i.id=p_item and i.head=p_revision and commercial_work.qualified_title(p_item,p_revision)
 and q.revoked_at is null and q.application_revision=a.updated_at
 and (r.qualification_id=q.id or (i.supplier_role='creator' and r.qualification_id is null))
 limit 1
$$;

create function book_sales.digital_lock_source(p_item uuid,p_revision integer) returns uuid
language plpgsql security invoker set search_path='' as $$
declare src supply_work.items; qid uuid;
begin
 select * into strict src from supply_work.items where id=p_item;
 perform 1 from public.portal_accounts where user_id=src.owner_id for share;
 perform 1 from public.supplier_applications where id=src.application_id for share;
 perform 1 from public.supplier_relationships where user_id=src.owner_id for share;
 perform 1 from supply_work.items where id=p_item for update;
 qid:=book_sales.digital_source_fingerprint(p_item,p_revision);
 if qid is null then raise exception 'Current verified qualification required';end if;
 perform 1 from supply_work.qualifications where id=qid and revoked_at is null for share;
 if not found or book_sales.digital_source_fingerprint(p_item,p_revision) is distinct from qid then raise exception 'Qualification changed';end if;
 return qid;
end $$;

create function public.book_open_digital_delivery(p_item uuid,p_revision integer,p_volume integer,p_work text,p_pages integer[],p_permission text,p_until timestamptz)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid; qid text; src supply_work.items; v supply_work.revisions; w text; ed text; u text; n integer; d uuid; lang text; fmt text;
begin
 actor:=commercial_work.admin();
 perform 1 from commercial_work.delegation where user_id=actor and scope='rights' for share;
 if not commercial_work.allowed(actor,'rights') then raise insufficient_privilege;end if;
 if p_volume is null or p_volume not between 1 and 10000 or p_pages is null or array_ndims(p_pages) is distinct from 1
 or cardinality(p_pages) not between 1 and 100 or exists(select 1 from unnest(p_pages) x where x is null or x not between 1 and 1000)
 or (select sum(x) from unnest(p_pages) x)>10000
 or length(btrim(coalesce(p_permission,''))) not between 1 and 300
 or p_until is null or p_until<=now() or p_until>now()+interval '30 days' then raise exception 'Invalid delivery scope';end if;
 qid:=book_sales.digital_lock_source(p_item,p_revision);
 select * into strict src from supply_work.items where id=p_item;
 select * into strict v from supply_work.revisions where item_id=p_item and revision=p_revision;
 if src.owner_id=actor then raise insufficient_privilege;end if;
 if src.supplier_role='creator' and v.fields->'requested_scope'->>'territory' is distinct from 'WORLD' then raise exception 'Worldwide submission required for this route';end if;
 lang:=btrim(v.fields->>'language');
 fmt:=case v.fields->>'content_kind' when 'MANGA' then 'pages' when 'LIGHT_NOVEL' then 'text' end;
 if lang is null or length(lang) not between 1 and 48 or fmt is null
 or lower(btrim(coalesce(v.fields->>'format',''))) not in (fmt,case when fmt='pages' then 'page images' else 'text' end)
 then raise exception 'Only supported page image or text delivery is available';end if;
 if exists(select 1 from supply_work.chapter_deliveries where item_id=p_item and revision=p_revision)
 or exists(select 1 from book_sales.digital_delivery_plan where item_id=p_item and revision=p_revision) then raise exception 'Delivery plan already exists';end if;
 w:=coalesce(nullif(btrim(p_work),''),'print/'||p_item::text);
 perform pg_advisory_xact_lock(hashtextextended(lower(v.title)||'/'||(v.fields->>'content_kind'),76122));
 if nullif(btrim(p_work),'') is null then
  if exists(select 1 from manga_analytics.dim_work where lower(title)=lower(v.title) and content_kind=v.fields->>'content_kind' and work_id<>w) then raise exception 'Existing work requires explicit mapping';end if;
  insert into manga_analytics.dim_work(work_id,title,content_kind) values(w,v.title,v.fields->>'content_kind') on conflict(work_id) do nothing;
 end if;
 if not exists(select 1 from manga_analytics.dim_work where work_id=w and title=v.title and content_kind=v.fields->>'content_kind') then raise exception 'Exact work mapping required';end if;
 perform pg_advisory_xact_lock(hashtextextended(w||'/'||p_volume,76121));
 if exists(select 1 from book_sales.volumes b join book_sales.editions e using(volume_id) where b.work_id=w and b.volume_number=p_volume and e.format='digital')
 or exists(select 1 from book_sales.digital_delivery_plan where work_id=w and volume_number=p_volume and expires_at>now() and revoked_at is null)
 then raise exception 'Volume already has a digital edition or active plan';end if;
 ed:='digital/'||p_item||'/'||p_revision;
 insert into manga_analytics.dim_edition(edition_id,work_id,language_code,format_code) values(ed,w,lang,fmt);
 insert into book_sales.digital_delivery_plan(item_id,revision,work_id,dimension_edition,volume_number,source_fingerprint,opened_by,permission_ref,expires_at)
 values(p_item,p_revision,w,ed,p_volume,qid,actor,btrim(p_permission),p_until);
 for n in 1..cardinality(p_pages) loop
  u:=ed||'/'||n;
  insert into manga_analytics.dim_reading_unit(reading_unit_id,edition_id,unit_position) values(u,ed,n);
  insert into manga_analytics.dim_release(release_version_id,reading_unit_id) values(u||'/1',u);
  insert into supply_work.chapter_deliveries(item_id,revision,release_version_id,submission_permission_ref,expires_at,page_count)
    values(p_item,p_revision,u||'/1',btrim(p_permission),p_until,p_pages[array_lower(p_pages,1)+n-1]) returning id into d;
 end loop;
 return d;
end $$;

create function book_sales.digital_manifest(p_item uuid,p_revision integer) returns jsonb
language sql stable security invoker set search_path='' as $$
 select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'position',r.unit_position,'expected',d.page_count,
 'received',coalesce(m.pages,0),'digest',m.digest,'valid',d.revoked_at is null and d.expires_at>now() and d.listing_id is null
 and coalesce(m.pages,0)=d.page_count and not exists(select 1 from supply_work.chapter_assets a where a.delivery_id=d.id and a.page_no not between 1 and d.page_count)) order by r.unit_position),'[]'::jsonb)
 from book_sales.digital_delivery_plan p join supply_work.chapter_deliveries d on d.item_id=p.item_id and d.revision=p.revision
 join manga_analytics.dim_reading_unit_release r on r.release_version_id=d.release_version_id and r.edition_id=p.dimension_edition
 left join supply_work.chapter_manifests m on m.delivery_id=d.id
 where p.item_id=p_item and p.revision=p_revision
$$;

create function public.book_digital_workflow(p_item uuid,p_revision integer) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare actor uuid; p book_sales.digital_delivery_plan; qid text; m jsonb; ready boolean; is_rights boolean; is_finance boolean;
begin
 actor:=commercial_work.admin();qid:=book_sales.digital_source_fingerprint(p_item,p_revision);
 is_rights:=commercial_work.allowed(actor,'rights');is_finance:=commercial_work.allowed(actor,'finance');
 select * into p from book_sales.digital_delivery_plan where item_id=p_item and revision=p_revision;
 m:=book_sales.digital_manifest(p_item,p_revision);
 ready:=p.item_id is not null and p.revoked_at is null and p.expires_at>now() and qid is not null and qid=p.source_fingerprint and jsonb_array_length(m)>0
 and not exists(select 1 from jsonb_array_elements(m) x where x->>'valid' is distinct from 'true');
 return jsonb_build_object('qualified',qid is not null,'can_open',is_rights and qid is not null and p.item_id is null
 and not exists(select 1 from supply_work.chapter_deliveries where item_id=p_item and revision=p_revision),
 'plan',case when p.item_id is not null then jsonb_build_object('work',p.work_id,'volume',p.volume_number,'expires',p.expires_at,
 'approval',p.approval_id,'permission',p.permission_ref,'reviewed_at',p.reviewed_at,'revoked_at',p.revoked_at) end,
 'can_revoke',is_rights and p.item_id is not null and p.revoked_at is null and not exists(select 1 from book_sales.release_approvals a where a.id=p.approval_id and a.edition_id is not null),
 'chapters',m,'manifest_digest',encode(sha256(convert_to(m::text,'UTF8')),'hex'),'ready',coalesce(ready,false),
 'can_review',coalesce(ready,false) and p.approval_id is null and is_rights and is_finance,
 'publishers',case when is_rights and is_finance then coalesce((select jsonb_agg(jsonb_build_object('id',a.user_id,'label',a.email) order by a.email)
 from (select s.user_id,u.email from public.staff_roles s join auth.users u on u.id=s.user_id
 where s.role='dept_admin' and s.user_id<>actor and u.email_confirmed_at is not null and u.email is not null order by u.email limit 50) a),'[]'::jsonb) else '[]'::jsonb end);
end $$;

create function public.book_review_digital_delivery(p_item uuid,p_revision integer,p_publisher uuid,p_manifest text,p_net integer,p_tax integer,p_rights text,p_terms text,p_editorial text,p_finance text,p_publication text,p_from timestamptz,p_until timestamptz)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid; qid text; p book_sales.digital_delivery_plan; v supply_work.revisions; m jsonb; chapters jsonb; a uuid; cap timestamptz;
begin
 actor:=commercial_work.admin();
 perform 1 from commercial_work.delegation where user_id=actor and scope in ('rights','finance') order by scope for share;
 if not commercial_work.allowed(actor,'rights') or not commercial_work.allowed(actor,'finance') or p_publisher is null or p_publisher=actor
 or not exists(select 1 from public.staff_roles s join auth.users u on u.id=s.user_id where s.user_id=p_publisher and s.role='dept_admin' and u.email_confirmed_at is not null for share of s)
 then raise insufficient_privilege;end if;
 qid:=book_sales.digital_lock_source(p_item,p_revision);
 select * into strict p from book_sales.digital_delivery_plan where item_id=p_item and revision=p_revision for update;
 select * into strict v from supply_work.revisions where item_id=p_item and revision=p_revision;
 if p.approval_id is not null or p.revoked_at is not null or p.expires_at<=now() or p.source_fingerprint is distinct from qid
 or p_net is null or p_net not between 1 and 100000000 or p_tax is null or p_tax not between 0 and 100000000
 or p_from is null or p_until is null or p_until<=greatest(now(),p_from) or p_until>now()+interval '366 days'
 or exists(select 1 from unnest(array[p_rights,p_terms,p_editorial,p_finance,p_publication]) r where length(btrim(coalesce(r,''))) not between 1 and 300)
 then raise exception 'Current complete review required';end if;
 -- No arbitrary scope extension for structured creator submissions.
 if jsonb_typeof(v.fields->'requested_scope')='object' and
 ((v.fields->'requested_scope'->>'territory') is distinct from 'WORLD'
 or (v.fields->'requested_scope' ? 'from' and (p_from at time zone 'Asia/Manila')::date<(v.fields->'requested_scope'->>'from')::date)
 or (v.fields->'requested_scope' ? 'until' and (p_until at time zone 'Asia/Manila')::date>(v.fields->'requested_scope'->>'until')::date))
 then raise exception 'Publication outside submitted scope';end if;
 m:=book_sales.digital_manifest(p_item,p_revision);
 if jsonb_array_length(m)=0 or exists(select 1 from jsonb_array_elements(m) x where x->>'valid' is distinct from 'true')
 or p_manifest is distinct from encode(sha256(convert_to(m::text,'UTF8')),'hex') then raise exception 'Delivery manifest changed or incomplete';end if;
 select jsonb_agg(jsonb_build_object('id',x->>'id','digest',x->>'digest') order by (x->>'position')::integer) into chapters from jsonb_array_elements(m) x;
 select least(p.expires_at,now()+interval '7 days',min(valid_until)) into cap from commercial_work.delegation where user_id=actor and scope in ('rights','finance');
 insert into book_sales.release_approvals(item_id,revision,publisher_id,work_id,volume_number,title,chapters,item_net,unit_tax,
 delegation_ref,terms_ref,rights_ref,editorial_ref,finance_ref,publication_ref,sale_from,sale_until,approved_until)
 values(p_item,p_revision,p_publisher,p.work_id,p.volume_number,v.title,chapters,p_net,p_tax,
 (select authority_ref from commercial_work.delegation where user_id=actor and scope='rights'),btrim(p_terms),btrim(p_rights),btrim(p_editorial),btrim(p_finance),btrim(p_publication),p_from,p_until,cap) returning id into a;
 update book_sales.digital_delivery_plan set approval_id=a,reviewed_by=actor,reviewed_at=statement_timestamp() where item_id=p_item and revision=p_revision;
 return a;
end $$;

-- The existing publication function consumes the approved manifest atomically.
-- For new UI approvals, recheck reviewer scope and exact current qualification
-- in the same transaction before accepting the publication receipt.
create function book_sales.digital_review_guard() returns trigger language plpgsql security invoker set search_path='' as $$
declare p book_sales.digital_delivery_plan;
begin
 if old.edition_id is null and new.edition_id is not null then
  select * into p from book_sales.digital_delivery_plan where approval_id=old.id;
  if found then
   perform 1 from commercial_work.delegation where user_id=p.reviewed_by and scope in ('rights','finance') order by scope for share;
   if p.reviewed_by=old.publisher_id or p.revoked_at is not null or p.expires_at<=now()
   or not commercial_work.allowed(p.reviewed_by,'rights') or not commercial_work.allowed(p.reviewed_by,'finance')
   or book_sales.digital_lock_source(p.item_id,p.revision) is distinct from p.source_fingerprint
   then raise exception 'Independent digital approval no longer current';end if;
  end if;
 end if;
 return new;
end $$;
create trigger digital_review_guard before update of edition_id on book_sales.release_approvals
for each row execute function book_sales.digital_review_guard();

revoke all on function book_sales.digital_source_fingerprint(uuid,integer),book_sales.digital_lock_source(uuid,integer),
 book_sales.digital_manifest(uuid,integer),book_sales.digital_review_guard() from public,anon,authenticated,service_role;
revoke all on function public.book_open_digital_delivery(uuid,integer,integer,text,integer[],text,timestamptz),
 public.book_digital_workflow(uuid,integer),
 public.book_review_digital_delivery(uuid,integer,uuid,text,integer,integer,text,text,text,text,text,timestamptz,timestamptz)
 from public,anon,authenticated,service_role;
grant execute on function public.book_open_digital_delivery(uuid,integer,integer,text,integer[],text,timestamptz),
 public.book_digital_workflow(uuid,integer),
 public.book_review_digital_delivery(uuid,integer,uuid,text,integer,integer,text,text,text,text,text,timestamptz,timestamptz) to authenticated;

-- Preserve historical evidence; a revoked or expired delivery requires a new submission revision.
create function public.book_revoke_digital_delivery(p_item uuid,p_revision integer) returns void
language plpgsql security definer set search_path='' as $$
declare actor uuid; p book_sales.digital_delivery_plan; approval book_sales.release_approvals;
begin
 actor:=commercial_work.admin();
 perform 1 from commercial_work.delegation where user_id=actor and scope='rights' for share;
 if not commercial_work.allowed(actor,'rights') then raise insufficient_privilege;end if;
 -- Lock an existing approval before the plan, matching the publication writer.
 select * into strict p from book_sales.digital_delivery_plan where item_id=p_item and revision=p_revision;
 if p.approval_id is not null then
  select * into strict approval from book_sales.release_approvals where id=p.approval_id for update;
  if approval.edition_id is not null then raise exception 'Published edition requires existing rights remedy';end if;
 end if;
 perform 1 from supply_work.items where id=p_item for update;
 select * into strict p from book_sales.digital_delivery_plan where item_id=p_item and revision=p_revision for update;
 if p.revoked_at is not null then return;end if;
 if p.approval_id is distinct from approval.id then raise exception 'Approval changed; refresh';end if;
 update book_sales.digital_delivery_plan set revoked_at=statement_timestamp(),revoked_by=actor where item_id=p_item and revision=p_revision;
 update supply_work.chapter_deliveries set revoked_at=statement_timestamp()
 where item_id=p_item and revision=p_revision and listing_id is null and revoked_at is null;
 update book_sales.release_approvals set revoked_at=statement_timestamp() where id=p.approval_id and edition_id is null and revoked_at is null;
end $$;
revoke all on function public.book_revoke_digital_delivery(uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.book_revoke_digital_delivery(uuid,integer) to authenticated;

-- The existing service-only upload API keeps its original owner/role/expiry checks.
-- New plans also require the same currently verified qualification and nonrevoked plan.
create or replace function public.supplier_chapter_deliveries(p_actor uuid,p_item uuid)
returns table(id uuid, unit_position integer, kind text, page_count integer, received integer[])
language sql stable security definer set search_path='' as $$
 select d.id,r.unit_position,r.content_kind,d.page_count,array(select a.page_no from supply_work.chapter_assets a where a.delivery_id=d.id order by a.page_no)
 from supply_work.chapter_deliveries d join supply_work.items i on i.id=d.item_id and i.head=d.revision
 join supply_work.revisions v on v.item_id=i.id and v.revision=i.head and v.state='submitted'
 join manga_analytics.dim_reading_unit_release r on r.release_version_id=d.release_version_id
 left join book_sales.digital_delivery_plan p on p.item_id=d.item_id and p.revision=d.revision
 where i.owner_id=p_actor and i.supplier_role=supply_work.active_role(p_actor) and i.id=p_item
 and d.expires_at>now() and d.revoked_at is null and d.listing_id is null
 and (p.item_id is null or (p.revoked_at is null and p.source_fingerprint=book_sales.digital_source_fingerprint(d.item_id,d.revision)))
 order by r.unit_position
$$;
revoke all on function public.supplier_chapter_deliveries(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.supplier_chapter_deliveries(uuid,uuid) to service_role;
