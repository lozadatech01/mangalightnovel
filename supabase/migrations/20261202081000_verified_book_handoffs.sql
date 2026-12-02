-- Trusted reviewers record the exact upstream decision. Editorial can execute only its assigned, unchanged package.
create table book_sales.handoffs (
 id uuid primary key default gen_random_uuid(), item_id uuid not null, revision integer not null,
 foreign key(item_id,revision) references supply_work.revisions,
 kind text not null check(kind in ('digital','print')), reviewer uuid not null references auth.users, operator_id uuid not null references auth.users,
 check(reviewer<>operator_id), decision_ref text not null unique check(trim(decision_ref)<>''),
 valid_until timestamptz not null, revoked_at timestamptz, applied_at timestamptz, result_id uuid,
 check((result_id is null)=(applied_at is null)),
 work_id text not null check(length(trim(work_id)) between 1 and 160),
 work_title text not null check(length(trim(work_title)) between 1 and 180),
 content_kind text not null check(content_kind in ('MANGA','LIGHT_NOVEL'))
);
create table book_sales.digital_handoff (
 id uuid primary key references book_sales.handoffs,
 edition_key text not null,language_code text not null,format_code text not null,
 unit_key text not null, unit_number integer not null check(unit_number>0),
 release_key text not null unique, pages integer not null check(pages between 1 and 1000),
 publisher_key text, publisher_name text, publisher_proof text,
 check((publisher_key is null)=(publisher_name is null) and (publisher_key is null)=(publisher_proof is null)),
 permission_ref text not null check(trim(permission_ref)<>''), submission_until timestamptz not null
);
create table book_sales.print_handoff (
 id uuid primary key references book_sales.handoffs, volume_number integer not null check(volume_number>0),
 volume_title text not null check(length(trim(volume_title)) between 1 and 180),
 item_net integer not null check(item_net>0), unit_tax integer not null check(unit_tax>=0), delivery_fee integer not null check(delivery_fee>=0),
 terms_ref text not null check(trim(terms_ref)<>''),rights_ref text not null check(trim(rights_ref)<>''),
 finance_ref text not null check(trim(finance_ref)<>''),sale_from timestamptz not null,sale_until timestamptz not null check(sale_until>sale_from),
 receipt_ref text not null unique check(trim(receipt_ref)<>''), inspection_ref text not null unique check(trim(inspection_ref)<>''),
 location text not null check(trim(location)<>''),received_at timestamptz not null,accepted_units integer not null check(accepted_units>0),
 landed_unit_cost integer not null check(landed_unit_cost>=0)
);
alter table book_sales.handoffs enable row level security;
alter table book_sales.print_handoff enable row level security;
alter table book_sales.digital_handoff enable row level security;
revoke all on book_sales.handoffs,book_sales.print_handoff,book_sales.digital_handoff from public,anon,authenticated,service_role;
create function public.book_handoff_list(p_actor uuid,p_item uuid,p_revision integer) returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(to_jsonb(x) order by x.work_title,x.id),'[]'::jsonb) from (
 select h.id,h.kind,h.item_id,h.revision,h.work_title,h.result_id,h.valid_until,
 d.unit_number,d.pages,p.volume_number,p.accepted_units,p.location,p.item_net,p.unit_tax,p.delivery_fee,
 case when h.result_id is not null then 'completed' when h.revoked_at is not null or least(h.valid_until,case h.kind when 'digital' then d.submission_until else p.sale_until end)<=now() then 'expired'
 when i.head<>h.revision then 'changed' else 'ready' end as state
 from book_sales.handoffs h join supply_work.items i on i.id=h.item_id
 left join book_sales.digital_handoff d on d.id=h.id and h.kind='digital'
 left join book_sales.print_handoff p on p.id=h.id and h.kind='print'
 where h.operator_id=p_actor and (d.id is not null or p.id is not null)
 and ((p_item is null and p_revision is null) or (h.item_id=p_item and h.revision=p_revision))
 and exists(select 1 from public.staff_roles s join auth.users u on u.id=s.user_id where s.user_id=p_actor and s.role='dept_admin' and u.email_confirmed_at is not null)
 order by (h.result_id is null) desc,h.work_title,h.id limit 100) x;
$$;
create function public.book_apply_handoff(p_actor uuid,p_id uuid,p_item uuid,p_revision integer)
returns uuid language plpgsql security definer set search_path='' as $$
declare h book_sales.handoffs;d book_sales.digital_handoff;p book_sales.print_handoff;
 src supply_work.items;volume uuid;edition book_sales.editions;result uuid;
begin
 perform 1 from public.staff_roles s join auth.users u on u.id=s.user_id where s.user_id=p_actor and s.role='dept_admin' and u.email_confirmed_at is not null for share of s;
 if not found then raise insufficient_privilege;end if;
 select * into strict h from book_sales.handoffs where id=p_id and operator_id=p_actor and item_id=p_item and revision=p_revision for update;
 if h.result_id is not null then return h.result_id;end if;
 if h.revoked_at is not null or h.valid_until<=now() then raise exception 'Handoff no longer active';end if;
 select * into strict src from supply_work.items where id=h.item_id for update;
 if src.owner_id in (h.reviewer,h.operator_id) or src.head<>h.revision or not exists(select 1 from supply_work.revisions r where r.item_id=src.id and r.revision=src.head and r.state='submitted')
 or supply_work.active_role(src.owner_id) is distinct from src.supplier_role
 or not exists(select 1 from public.supplier_applications a where a.id=src.application_id and a.user_id=src.owner_id and a.status='verified' and a.reviewed_at is not null for share)
 then raise exception 'Verified supplier submission changed';end if;
 insert into manga_analytics.dim_work values(h.work_id,h.work_title,h.content_kind) on conflict do nothing;
 if not exists(select 1 from manga_analytics.dim_work w where w.work_id=h.work_id and w.title=h.work_title and w.content_kind=h.content_kind for share) then raise exception 'Work identity conflict';end if;
 if h.kind='digital' then
   select * into strict d from book_sales.digital_handoff where id=h.id for share;
   if d.submission_until<=now() then raise exception 'Submission window closed';end if;
   insert into manga_analytics.dim_edition values(d.edition_key,h.work_id,d.language_code,d.format_code) on conflict do nothing;
   if not exists(select 1 from manga_analytics.dim_edition e where e.edition_id=d.edition_key and e.work_id=h.work_id and e.language_code=d.language_code and e.format_code=d.format_code for share) then raise exception 'Edition identity conflict';end if;
   insert into manga_analytics.dim_reading_unit values(d.unit_key,d.edition_key,d.unit_number) on conflict do nothing;
   if not exists(select 1 from manga_analytics.dim_reading_unit u where u.reading_unit_id=d.unit_key and u.edition_id=d.edition_key and u.unit_position=d.unit_number for share) then raise exception 'Chapter identity conflict';end if;
   if d.publisher_key is not null then
    insert into manga_analytics.dim_publisher values(d.publisher_key,d.publisher_name) on conflict do nothing;
    if not exists(select 1 from manga_analytics.dim_publisher b where b.publisher_id=d.publisher_key and b.display_name=d.publisher_name for share) then raise exception 'Publisher identity conflict';end if;
   end if;
   insert into manga_analytics.dim_release values(d.release_key,d.unit_key,d.publisher_key,d.publisher_proof) on conflict do nothing;
   if not exists(select 1 from manga_analytics.dim_release r where r.release_version_id=d.release_key and r.reading_unit_id=d.unit_key and r.publisher_id is not distinct from d.publisher_key and r.publisher_evidence_ref is not distinct from d.publisher_proof for share) then raise exception 'Release identity conflict';end if;
   insert into supply_work.chapter_deliveries(item_id,revision,release_version_id,submission_permission_ref,expires_at,page_count)
    values(src.id,src.head,d.release_key,d.permission_ref,d.submission_until,d.pages) returning id into result;
 else
   select * into strict p from book_sales.print_handoff where id=h.id for share;
   if p.sale_until<=now() or p.received_at>now() then raise exception 'Ineligible print receipt or sale period';end if;
   perform pg_advisory_xact_lock(hashtextextended(h.work_id||'/'||p.volume_number,76121));
   insert into book_sales.volumes values(gen_random_uuid(),h.work_id,p.volume_number,p.volume_title) on conflict(work_id,volume_number) do nothing;
   select volume_id into strict volume from book_sales.volumes where work_id=h.work_id and volume_number=p.volume_number and title=p.volume_title;
   select * into edition from book_sales.editions e where e.volume_id=volume and e.format='print' for update;
   if found then
    if (edition.item_net,edition.unit_tax,edition.shipping,edition.terms_ref,edition.rights_ref,edition.supplier_key,edition.holder_bps,edition.sale_from,edition.sale_until)
      is distinct from (p.item_net,p.unit_tax,p.delivery_fee,p.terms_ref,p.rights_ref,src.owner_id::text,0,p.sale_from,p.sale_until) or edition.paused_at is not null
     then raise exception 'Print offer differs from approved terms';end if;
   else
    insert into book_sales.editions(edition_id,volume_id,format,offer_revision,supplier_key,item_net,unit_tax,shipping,terms_ref,rights_ref,holder_bps,sale_from,sale_until,continued_access)
     values(gen_random_uuid(),volume,'print',1,src.owner_id::text,p.item_net,p.unit_tax,p.delivery_fee,p.terms_ref,p.rights_ref,0,p.sale_from,p.sale_until,false) returning * into edition;
   end if;
   insert into book_sales.stock_lots(lot_id,edition_id,location,received_at,accepted_units,cost_centavos,acceptance_ref)
    values(h.id,edition.edition_id,p.location,p.received_at,p.accepted_units,p.landed_unit_cost,p.receipt_ref) returning lot_id into result;
 end if;
 update book_sales.handoffs set result_id=result,applied_at=statement_timestamp() where id=h.id;
 return result;
end $$;
revoke all on function public.book_handoff_list(uuid,uuid,integer),public.book_apply_handoff(uuid,uuid,uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.book_handoff_list(uuid,uuid,integer),public.book_apply_handoff(uuid,uuid,uuid,integer) to service_role;
