create table book_sales.digital_agreement (
 id uuid primary key default gen_random_uuid(),
 item_id uuid not null,
 revision integer not null,
 sequence integer not null check(sequence>0),
 source_fingerprint text not null,
 net integer not null check(net between 1 and 100000000),
 tax integer not null check(tax between 0 and 100000000),
 sale_from timestamptz not null,
 sale_until timestamptz not null check(sale_until>sale_from),
 proposed_by uuid not null references auth.users(id),
 proposed_at timestamptz not null default statement_timestamp(),
 response text check(response in ('accepted','changes_requested')),
 response_note text check(length(response_note)<=1500),
 responded_by uuid references auth.users(id),
 responded_at timestamptz,
 unique(item_id,revision,sequence),
 foreign key(item_id,revision) references book_sales.digital_delivery_plan(item_id,revision),
 check((response is null and responded_by is null and responded_at is null and response_note is null) or (response is not null and responded_by is not null and responded_at is not null and responded_by<>proposed_by))
);
alter table book_sales.digital_agreement enable row level security;
revoke all on book_sales.digital_agreement from public,anon,authenticated,service_role;

create function public.book_propose_digital_agreement(p_item uuid,p_revision integer,p_expected uuid,p_net integer,p_tax integer,p_from timestamptz,p_until timestamptz) returns uuid
language plpgsql security definer set search_path to '' as $$
declare actor uuid; q text; p book_sales.digital_delivery_plan; v supply_work.revisions; last_offer book_sales.digital_agreement; out_id uuid;
begin
 actor:=commercial_work.admin();
 perform 1 from commercial_work.delegation where user_id=actor and scope in ('rights','finance') order by scope for share;
 if not commercial_work.allowed(actor,'rights') or not commercial_work.allowed(actor,'finance') then raise insufficient_privilege; end if;
 q:=book_sales.digital_lock_source(p_item,p_revision);
 select * into strict p from book_sales.digital_delivery_plan where item_id=p_item and revision=p_revision for update;
 select * into strict v from supply_work.revisions where item_id=p_item and revision=p_revision;
 if p.approval_id is not null or p.revoked_at is not null or p.expires_at<=now() or p.source_fingerprint is distinct from q
 or p_net is null or p_net not between 1 and 100000000 or p_tax is null or p_tax not between 0 and 100000000
 or p_from is null or p_until is null or p_until<=greatest(now(),p_from) or p_until>now()+interval '366 days'
 then raise exception 'Current unapproved delivery and valid terms required'; end if;
 if jsonb_typeof(v.fields->'requested_scope')='object' and
 ((v.fields->'requested_scope'->>'territory') is distinct from 'WORLD'
 or (v.fields->'requested_scope' ? 'from' and (p_from at time zone 'Asia/Manila')::date<(v.fields->'requested_scope'->>'from')::date)
 or (v.fields->'requested_scope' ? 'until' and (p_until at time zone 'Asia/Manila')::date>(v.fields->'requested_scope'->>'until')::date))
 then raise exception 'Publication outside submitted scope';end if;
 select * into last_offer from book_sales.digital_agreement where item_id=p_item and revision=p_revision order by sequence desc limit 1;
 if last_offer.id is distinct from p_expected then raise exception 'Agreement changed; reload'; end if;
 if last_offer.id is not null and (last_offer.net,last_offer.tax,last_offer.sale_from,last_offer.sale_until) is not distinct from (p_net,p_tax,p_from,p_until) then
   if last_offer.response is distinct from 'changes_requested' then return last_offer.id; end if;
   raise exception 'Revise the requested terms before resubmitting';
 end if;
 insert into book_sales.digital_agreement(item_id,revision,sequence,source_fingerprint,net,tax,sale_from,sale_until,proposed_by)
 values(p_item,p_revision,coalesce(last_offer.sequence,0)+1,q,p_net,p_tax,p_from,p_until,actor) returning id into out_id;
 return out_id;
end $$;
create function public.book_respond_digital_agreement(p_item uuid,p_revision integer,p_offer uuid,p_response text,p_note text) returns text
language plpgsql security definer set search_path to '' as $$
declare actor uuid:=auth.uid(); q text; p book_sales.digital_delivery_plan; a book_sales.digital_agreement; src supply_work.items;
begin
 select * into src from supply_work.items where id=p_item and owner_id=actor;
 if not found or supply_work.active_role(actor) is distinct from src.supplier_role
 or not exists(select 1 from auth.users u where u.id=actor and u.email_confirmed_at is not null) then raise insufficient_privilege;end if;
 if p_response is null or p_response not in ('accepted','changes_requested') or length(btrim(coalesce(p_note,'')))>1500
 or (p_response='changes_requested' and length(btrim(coalesce(p_note,'')))<5) then raise exception 'Valid response required';end if;
 q:=book_sales.digital_lock_source(p_item,p_revision);
 select * into strict p from book_sales.digital_delivery_plan where item_id=p_item and revision=p_revision for update;
 select * into strict a from book_sales.digital_agreement where item_id=p_item and revision=p_revision order by sequence desc limit 1;
 if a.id is distinct from p_offer or a.proposed_by=actor or p.approval_id is not null or p.revoked_at is not null or p.expires_at<=now()
 or a.sale_until<=now() or p.source_fingerprint is distinct from q or a.source_fingerprint is distinct from q
 then raise exception 'Current agreement required';end if;
 if a.response is not null then
 if a.response=p_response and a.response_note is not distinct from nullif(btrim(coalesce(p_note,'')),'') then return a.response;end if;
 raise exception 'Response already recorded';
 end if;
 update book_sales.digital_agreement set response=p_response,response_note=nullif(btrim(coalesce(p_note,'')),''),responded_by=actor,responded_at=statement_timestamp() where id=a.id;
 return p_response;
end $$;
create function public.book_digital_agreements(p_item uuid,p_revision integer) returns jsonb
language plpgsql stable security definer set search_path to '' as $$
declare actor uuid:=auth.uid(); src supply_work.items; p book_sales.digital_delivery_plan; staff boolean; supplier boolean; active boolean; latest book_sales.digital_agreement;
begin
 select * into src from supply_work.items where id=p_item;
 if not found or not exists(select 1 from auth.users u where u.id=actor and u.email_confirmed_at is not null) then return null;end if;
 staff:=exists(select 1 from public.staff_roles s where s.user_id=actor and s.role='dept_admin');
 supplier:=coalesce(src.owner_id=actor and supply_work.active_role(actor)=src.supplier_role,false);
 if not staff and not supplier then return null;end if;
 select * into p from book_sales.digital_delivery_plan where item_id=p_item and revision=p_revision;
 if not found then return null;end if;
 active:=p.approval_id is null and p.revoked_at is null and p.expires_at>now() and p.source_fingerprint=book_sales.digital_source_fingerprint(p_item,p_revision);
 select * into latest from book_sales.digital_agreement where item_id=p_item and revision=p_revision order by sequence desc limit 1;
 return jsonb_build_object('can_propose',coalesce(active and staff and commercial_work.allowed(actor,'rights') and commercial_work.allowed(actor,'finance'),false),
 'can_respond',coalesce(active and supplier and latest.id is not null and latest.response is null and latest.sale_until>now(),false),
 'approved',p.approval_id is not null,
 'offers',coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'sequence',a.sequence,'net',a.net,'tax',a.tax,'sale_from',a.sale_from,'sale_until',a.sale_until,'proposed_at',a.proposed_at,'response',a.response,'response_note',a.response_note,'responded_at',a.responded_at) order by a.sequence desc) from book_sales.digital_agreement a where a.item_id=p_item and a.revision=p_revision),'[]'::jsonb));
end $$;
-- Final approval must bind the exact most recent mutually accepted proposal for the normal digital workflow.
-- Already published approvals and the older manually staged release path are not rewritten.
create function book_sales.require_digital_agreement() returns trigger language plpgsql set search_path to '' as $$
declare p book_sales.digital_delivery_plan; a book_sales.digital_agreement;
begin
 select * into p from book_sales.digital_delivery_plan where item_id=new.item_id and revision=new.revision for update;
 if not found then return new;end if;
 select * into a from book_sales.digital_agreement where item_id=new.item_id and revision=new.revision order by sequence desc limit 1;
 if a.id is null or a.response is distinct from 'accepted' or a.source_fingerprint is distinct from p.source_fingerprint
 or a.responded_by is distinct from (select owner_id from supply_work.items where id=new.item_id)
 or (new.item_net,new.unit_tax,new.sale_from,new.sale_until) is distinct from (a.net,a.tax,a.sale_from,a.sale_until)
 or new.terms_ref is distinct from 'digital-agreement/'||a.id::text
 then raise exception 'Accept the current exact publishing agreement before release approval';end if;
 return new;
end $$;
create trigger enforce_digital_agreement before insert on book_sales.release_approvals for each row execute function book_sales.require_digital_agreement();
revoke all on function book_sales.require_digital_agreement() from public,anon,authenticated,service_role;
revoke all on function public.book_propose_digital_agreement(uuid,integer,uuid,integer,integer,timestamptz,timestamptz),public.book_respond_digital_agreement(uuid,integer,uuid,text,text),public.book_digital_agreements(uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.book_propose_digital_agreement(uuid,integer,uuid,integer,integer,timestamptz,timestamptz),public.book_respond_digital_agreement(uuid,integer,uuid,text,text),public.book_digital_agreements(uuid,integer) to authenticated;
