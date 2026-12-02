-- A trusted rights and finance operator records exact, independently approved
-- terms and the ordered chapter manifest. Editorial can activate that package.
create table book_sales.release_approvals (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references supply_work.items (id),
  revision integer not null check (revision > 0),
  publisher_id uuid not null references auth.users (id),
  work_id text not null references manga_analytics.dim_work,
  volume_number integer not null check (volume_number > 0),
  title text not null check (char_length(btrim(title)) between 1 and 180),
  chapters jsonb not null check (jsonb_typeof(chapters) = 'array' and jsonb_array_length(chapters) between 1 and 100),
  item_net integer not null check (item_net > 0),
  unit_tax integer not null check (unit_tax >= 0),
  delegation_ref text not null check (btrim(delegation_ref) <> ''),
  terms_ref text not null check (btrim(terms_ref) <> ''),
  rights_ref text not null check (btrim(rights_ref) <> ''),
  editorial_ref text not null check (btrim(editorial_ref) <> ''),
  finance_ref text not null check (btrim(finance_ref) <> ''),
  publication_ref text not null unique check (btrim(publication_ref) <> ''),
  sale_from timestamptz not null,
  sale_until timestamptz not null check (sale_until > sale_from),
  approved_until timestamptz not null,
  revoked_at timestamptz,
  edition_id uuid unique references book_sales.editions,
  published_at timestamptz,
  foreign key (item_id, revision) references supply_work.revisions,
  check ((edition_id is null) = (published_at is null))
);
alter table book_sales.release_approvals enable row level security;
revoke all on book_sales.release_approvals from public, anon, authenticated, service_role;

create function public.book_release_options(p_actor uuid, p_item uuid, p_revision integer)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', a.id, 'item', a.item_id, 'revision', a.revision, 'title', a.title, 'number', a.volume_number,
    'chapters', jsonb_array_length(a.chapters), 'total_centavos', a.item_net::bigint+a.unit_tax,
    'starts', a.sale_from, 'ends', a.sale_until, 'edition_id', a.edition_id,
    'state', case when a.edition_id is not null then 'published'
      when a.revoked_at is not null or least(a.approved_until,a.sale_until) <= now() then 'expired'
      when i.head <> a.revision then 'changed' else 'ready' end
  ) order by a.published_at desc nulls first, a.id), '[]')
  from (select a.* from book_sales.release_approvals a
  where ((p_item is null and p_revision is null) or (a.item_id=p_item and a.revision=p_revision))
    and a.publisher_id=p_actor and exists (
    select 1 from public.staff_roles s join auth.users u on u.id=s.user_id
    where s.user_id=p_actor and s.role='dept_admin' and u.email_confirmed_at is not null
  ) order by a.published_at desc nulls first, a.id limit 50) a join supply_work.items i on i.id=a.item_id
$$;

create function public.book_publish_approved_digital(p_actor uuid, p_approval uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  approval book_sales.release_approvals;
  source supply_work.items;
  entry record;
  work_volume uuid;
  offer uuid := gen_random_uuid();
  listing uuid;
  chapter_edition text;
begin
  if not exists (select 1 from public.staff_roles s join auth.users u on u.id=s.user_id
    where s.user_id=p_actor and s.role='dept_admin' and u.email_confirmed_at is not null
    for share of s) then raise insufficient_privilege; end if;
  select * into strict approval from book_sales.release_approvals where id=p_approval and publisher_id=p_actor for update;
  if approval.edition_id is not null then return approval.edition_id; end if;
  if approval.revoked_at is not null or least(approval.approved_until,approval.sale_until)<=now()
    then raise exception 'Release approval is no longer current'; end if;
  select * into strict source from supply_work.items where id=approval.item_id for update;
  if source.owner_id=p_actor or source.head<>approval.revision or not exists (
    select 1 from supply_work.revisions r where r.item_id=source.id and r.revision=source.head and r.state='submitted'
  ) or not exists (
    select 1 from public.supplier_applications a where a.id=source.application_id
      and a.user_id=source.owner_id and a.status='verified' and a.reviewed_at is not null for share
  ) then raise exception 'Supplier submission or verification has changed'; end if;

  for entry in
    select c.ordinality as position, c.value->>'id' as key, c.value->>'digest' as digest,
      d.id as delivery, r.work_id, r.edition_id, r.unit_position
    from jsonb_array_elements(approval.chapters) with ordinality c(value, ordinality)
    left join supply_work.chapter_deliveries d on d.id::text=c.value->>'id'
      and d.item_id=source.id and d.revision=source.head and d.listing_id is null
    left join manga_analytics.dim_reading_unit_release r on r.release_version_id=d.release_version_id
    order by c.ordinality
  loop
    if entry.delivery is null or entry.digest is null or entry.digest !~ '^[a-f0-9]{64}$'
      or entry.work_id is distinct from approval.work_id or entry.unit_position is distinct from entry.position::integer
      or (chapter_edition is not null and chapter_edition is distinct from entry.edition_id)
      then raise exception 'Approved chapter manifest is invalid'; end if;
    chapter_edition := entry.edition_id;
  end loop;

  perform pg_advisory_xact_lock(hashtextextended(approval.work_id||'/'||approval.volume_number,76121));
  insert into book_sales.volumes (volume_id,work_id,volume_number,title)
    values (gen_random_uuid(),approval.work_id,approval.volume_number,approval.title)
    on conflict (work_id,volume_number) do nothing;
  select volume_id into strict work_volume from book_sales.volumes
    where work_id=approval.work_id and volume_number=approval.volume_number and title=approval.title;
  if exists (select 1 from book_sales.editions where volume_id=work_volume and format='digital')
    then raise exception 'Digital offer already exists for this volume'; end if;

  insert into book_sales.editions(edition_id,volume_id,format,offer_revision,supplier_key,item_net,unit_tax,
    shipping,terms_ref,rights_ref,holder_bps,sale_from,sale_until,continued_access)
  values(offer,work_volume,'digital',1,source.owner_id::text,approval.item_net,approval.unit_tax,0,
    approval.terms_ref,approval.rights_ref,8000,approval.sale_from,approval.sale_until,true);
  for entry in select value, ordinality from jsonb_array_elements(approval.chapters)
      with ordinality order by ordinality
  loop
    listing := supply_work.publish_worldwide_chapter((entry.value->>'id')::uuid,entry.value->>'digest',
      approval.rights_ref,approval.editorial_ref,approval.publication_ref,approval.sale_from,approval.sale_until);
    insert into book_sales.edition_chapters values(offer,listing,entry.ordinality::integer);
  end loop;
  update book_sales.release_approvals set edition_id=offer,published_at=statement_timestamp() where id=approval.id;
  return offer;
end $$;

revoke all on function public.book_release_options(uuid,uuid,integer),public.book_publish_approved_digital(uuid,uuid)
  from public,anon,authenticated,service_role;
grant execute on function public.book_release_options(uuid,uuid,integer),public.book_publish_approved_digital(uuid,uuid) to service_role;
