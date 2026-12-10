-- Contract evidence ledger. No automatic grant, contract signature or money movement.
create schema commercial_work;
revoke all on schema commercial_work from public,anon,authenticated,service_role;
create table commercial_work.delegation(user_id uuid not null references auth.users(id),scope text not null check(scope in ('rights','finance','owner','routine','acceptance','payment')),authority_ref text not null check(length(btrim(authority_ref)) between 1 and 200),valid_from timestamptz not null,valid_until timestamptz not null,revoked_at timestamptz,primary key(user_id,scope),check(valid_until>valid_from));
-- An independently verified Owner budget decision is staged by a trusted operator.
-- One budget is the whole related commitment group, not a per-invoice spending limit.
create table commercial_work.budget(id uuid primary key,related_ref text not null unique check(length(btrim(related_ref)) between 1 and 200),label text not null,ceiling bigint not null check(ceiling between 1 and 100000000000),owner_evidence text not null check(length(btrim(owner_evidence)) between 1 and 300),valid_until timestamptz not null,revoked_at timestamptz);
create table commercial_work.request(id uuid primary key,item_id uuid not null,revision integer not null,stage text not null check(stage in ('wholesale')),budget_id uuid not null references commercial_work.budget,amount bigint not null check(amount between 1 and 100000000000),quantity integer not null check(quantity between 1 and 1000000),exclusive boolean not null,scope text not null check(length(btrim(scope)) between 1 and 2000),requested_by uuid not null,requested_at timestamptz not null default statement_timestamp(),expires_at timestamptz not null,foreign key(item_id,revision) references supply_work.revisions(item_id,revision),unique(item_id,revision,stage),check(expires_at>requested_at));
create table commercial_work.print_quote(
 item_id uuid not null, revision integer not null, edition_ref text not null check(length(btrim(edition_ref)) between 1 and 160),
 volume_number integer not null check(volume_number between 1 and 10000),
 unit_cost integer not null check(unit_cost between 1 and 100000000), quantity integer not null check(quantity between 1 and 1000000),
 valid_until timestamptz not null, terms_ref text not null check(length(btrim(terms_ref)) between 1 and 300),
 submitted_by uuid not null, submitted_at timestamptz not null default statement_timestamp(),
 primary key(item_id,revision), foreign key(item_id,revision) references supply_work.revisions(item_id,revision),check(valid_until>submitted_at)
);
alter table commercial_work.print_quote enable row level security;
revoke all on commercial_work.print_quote from public,anon,authenticated,service_role;
create function commercial_work.qualified_title(p_item uuid,p_revision integer) returns boolean language sql stable security invoker set search_path='' as $$
select exists(select 1 from supply_work.items i join supply_work.revisions r on r.item_id=i.id and r.revision=i.head join supply_work.qualifications q on q.id=r.qualification_id join public.supplier_applications a on a.id=i.application_id where i.id=p_item and i.head=p_revision and i.supplier_role in ('creator','publisher') and r.state='submitted' and supply_work.active_role(i.owner_id)=i.supplier_role and q.owner_id=i.owner_id and q.application_id=a.id and q.revoked_at is null and q.application_revision=a.updated_at and a.status='verified' and r.fields->>'content_kind' in ('MANGA','LIGHT_NOVEL'))
$$;

create table commercial_work.review(request_id uuid not null references commercial_work.request,kind text not null check(kind in ('rights','finance','owner','routine')),actor uuid not null,evidence text not null check(length(btrim(evidence)) between 1 and 300),recorded_at timestamptz not null default statement_timestamp(),primary key(request_id,kind),unique(request_id,actor));
create table commercial_work.contract(request_id uuid primary key references commercial_work.request,contract_ref text not null unique check(length(btrim(contract_ref)) between 1 and 300),notice_ref text not null check(length(btrim(notice_ref)) between 1 and 300),recorded_by uuid not null,recorded_at timestamptz not null default statement_timestamp());
create table commercial_work.delivery(id uuid primary key,request_id uuid not null references commercial_work.contract,subject_ref text not null check(length(btrim(subject_ref)) between 1 and 160),quantity integer not null check(quantity>0),delivery_ref text not null check(length(btrim(delivery_ref)) between 1 and 300),submitted_by uuid not null,submitted_at timestamptz not null default statement_timestamp(),unique(request_id,delivery_ref));
create table commercial_work.acceptance(delivery_id uuid primary key references commercial_work.delivery,accepted_units integer not null check(accepted_units>=0),payable bigint not null check(payable>=0),acceptance_ref text not null unique check(length(btrim(acceptance_ref)) between 1 and 300),invoice_ref text not null check(length(btrim(invoice_ref)) between 1 and 300),actor uuid not null,recorded_at timestamptz not null default statement_timestamp());
create table commercial_work.payment(delivery_id uuid primary key references commercial_work.acceptance,provider_ref text not null unique check(length(btrim(provider_ref)) between 1 and 300),evidence_ref text not null check(length(btrim(evidence_ref)) between 1 and 300),amount bigint not null check(amount>0),actor uuid not null,confirmed_at timestamptz not null,recorded_at timestamptz not null default statement_timestamp());
alter table commercial_work.delegation enable row level security;
alter table commercial_work.budget enable row level security;
alter table commercial_work.request enable row level security;
alter table commercial_work.review enable row level security;
alter table commercial_work.contract enable row level security;
alter table commercial_work.delivery enable row level security;
alter table commercial_work.acceptance enable row level security;
alter table commercial_work.payment enable row level security;
revoke all on all tables in schema commercial_work from public,anon,authenticated,service_role;
create function commercial_work.admin() returns uuid language plpgsql stable security invoker set search_path='' as $$
declare actor uuid:=auth.uid();begin
 if not exists(select 1 from public.staff_roles s join auth.users u on u.id=s.user_id where s.user_id=actor and s.role='dept_admin' and u.email_confirmed_at is not null) then raise insufficient_privilege;end if;return actor;end $$;
create function commercial_work.allowed(p_actor uuid,p_scope text) returns boolean language sql stable security invoker set search_path='' as $$
select exists(select 1 from commercial_work.delegation d join public.staff_roles s on s.user_id=d.user_id and s.role='dept_admin' join auth.users u on u.id=d.user_id where d.user_id=p_actor and d.scope=p_scope and u.email_confirmed_at is not null and d.revoked_at is null and d.valid_from<=now() and d.valid_until>now())
$$;
create or replace function commercial_work.current_offer(p_item uuid,p_revision integer) returns boolean language sql stable security invoker set search_path='' as $$select commercial_work.qualified_title(p_item,p_revision) and exists(select 1 from commercial_work.print_quote q where q.item_id=p_item and q.revision=p_revision and q.valid_until>now())$$;
create function commercial_work.final_kind(p_id uuid) returns text language sql stable security invoker set search_path='' as $$
select case when not r.exclusive and r.stage in ('wholesale') and b.ceiling<=5000000 then 'routine' else 'owner' end from commercial_work.request r join commercial_work.budget b on b.id=r.budget_id where r.id=p_id
$$;
create function commercial_work.current_reviews(p_id uuid) returns boolean language sql stable security invoker set search_path='' as $$
select count(*)=3 and bool_and(commercial_work.allowed(v.actor,v.kind)) from commercial_work.review v where v.request_id=p_id and v.kind in ('rights','finance',commercial_work.final_kind(p_id))
$$;
create or replace function public.commercial_create(p_id uuid,p_item uuid,p_revision integer,p_stage text,p_budget uuid,p_amount bigint,p_quantity integer,p_exclusive boolean,p_scope text,p_until timestamptz) returns uuid language plpgsql security definer set search_path='' as $$
declare actor_id uuid;i supply_work.items;v commercial_work.print_quote;b commercial_work.budget;begin
 actor_id:=commercial_work.admin();
 if p_id is null or p_stage is distinct from 'wholesale' or p_amount is null or p_amount not between 1 and 100000000000 or p_quantity is null or p_quantity not between 1 and 1000000 or p_exclusive is null or p_until is null or p_until<=now() or p_until>now()+interval '30 days' or length(btrim(coalesce(p_scope,''))) not between 1 and 2000 then raise exception 'Invalid print commitment';end if;
 select * into strict i from supply_work.items where id=p_item for update;
 select * into strict v from commercial_work.print_quote where item_id=p_item and revision=p_revision;
 select * into strict b from commercial_work.budget where id=p_budget for share;
 if not commercial_work.current_offer(p_item,p_revision) or i.owner_id=actor_id or b.revoked_at is not null or b.valid_until<p_until or v.valid_until<p_until or b.ceiling<p_amount or p_quantity>v.quantity or p_amount is distinct from v.unit_cost::bigint*p_quantity then raise exception 'Exact current quote and budget required';end if;
 if exists(select 1 from commercial_work.request q where q.item_id=p_item and q.stage=p_stage and commercial_work.cancellation_state(q.id) is distinct from 'cancelled') then raise exception 'Existing commitment requires reviewed cancellation or amendment';end if;
 insert into commercial_work.request(id,item_id,revision,stage,budget_id,amount,quantity,exclusive,scope,requested_by,expires_at) values(p_id,p_item,p_revision,p_stage,p_budget,p_amount,p_quantity,p_exclusive,btrim(p_scope),actor_id,p_until);return p_id;end $$;
create function public.commercial_review(p_id uuid,p_kind text,p_evidence text) returns void language plpgsql security definer set search_path='' as $$
declare actor uuid; q commercial_work.request; b commercial_work.budget; reserved numeric;begin
 actor:=commercial_work.admin();
 if p_kind is null or p_kind not in ('rights','finance','owner','routine') or not commercial_work.allowed(actor,p_kind) or length(btrim(coalesce(p_evidence,''))) not between 1 and 300 then raise insufficient_privilege;end if;
 select * into strict q from commercial_work.request where id=p_id for update;select * into strict b from commercial_work.budget where id=q.budget_id for update;
 if q.requested_by=actor or q.expires_at<=now() or b.revoked_at is not null or b.valid_until<=now() or not commercial_work.current_offer(q.item_id,q.revision) then raise exception 'Current independent review required';end if;
 if p_kind in ('owner','routine') then
 if p_kind is distinct from commercial_work.final_kind(p_id) or (select count(*) from commercial_work.review v where v.request_id=p_id and v.kind in ('rights','finance') and commercial_work.allowed(v.actor,v.kind))<>2 then raise exception 'Independent rights and finance reviews required';end if;
 select coalesce(sum(r.amount),0) into reserved from commercial_work.request r where r.budget_id=b.id and exists(select 1 from commercial_work.review z where z.request_id=r.id and z.kind in ('owner','routine'));
 if reserved+q.amount>b.ceiling then raise exception 'Budget exhausted';end if;
 if q.stage in ('sample','bulk') and q.amount+(select coalesce(sum(r.amount),0) from commercial_work.request r where r.item_id=q.item_id and r.revision=q.revision and r.id<>q.id and exists(select 1 from commercial_work.review z where z.request_id=r.id and z.kind in ('owner','routine')))>(select (v.fields->>'price_centavos')::bigint from supply_work.revisions v where v.item_id=q.item_id and v.revision=q.revision) then raise exception 'Bid total exceeded';end if;
 end if;
 insert into commercial_work.review(request_id,kind,actor,evidence) values(p_id,p_kind,actor,btrim(p_evidence));
end $$;
create function public.commercial_record_contract(p_id uuid,p_contract text,p_notice text) returns void language plpgsql security definer set search_path='' as $$
declare actor uuid; q commercial_work.request; b commercial_work.budget;begin
 actor:=commercial_work.admin();select * into strict q from commercial_work.request where id=p_id for update;select * into strict b from commercial_work.budget where id=q.budget_id for share;
 if q.requested_by<>actor or q.expires_at<=now() or b.revoked_at is not null or b.valid_until<=now() or not commercial_work.current_offer(q.item_id,q.revision) or not commercial_work.current_reviews(p_id) then raise exception 'Authorized current commitment required';end if;
 insert into commercial_work.contract values(p_id,btrim(p_contract),btrim(p_notice),actor,statement_timestamp());
end $$;
create function public.commercial_submit_delivery(p_id uuid,p_contract uuid,p_subject text,p_quantity integer,p_reference text) returns void language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); q commercial_work.request;begin
 select r.* into strict q from commercial_work.request r join commercial_work.contract c on c.request_id=r.id where r.id=p_contract for update of r;
 if not exists(select 1 from supply_work.items i join auth.users u on u.id=i.owner_id where i.id=q.item_id and i.owner_id=actor and u.email_confirmed_at is not null and supply_work.active_role(actor)=i.supplier_role) then raise insufficient_privilege;end if;
 if p_quantity is null or p_quantity<1 or p_quantity+(select coalesce(sum(d.quantity),0) from commercial_work.delivery d where d.request_id=q.id)>q.quantity then raise exception 'Delivery exceeds contract scope';end if;
 insert into commercial_work.delivery(id,request_id,subject_ref,quantity,delivery_ref,submitted_by) values(p_id,q.id,btrim(p_subject),p_quantity,btrim(p_reference),actor);
end $$;
create function public.commercial_accept(p_delivery uuid,p_units integer,p_payable bigint,p_acceptance text,p_invoice text) returns void language plpgsql security definer set search_path='' as $$
declare actor uuid; d commercial_work.delivery; q commercial_work.request;begin
 actor:=commercial_work.admin();if not commercial_work.allowed(actor,'acceptance') then raise insufficient_privilege;end if;
 select * into strict d from commercial_work.delivery where id=p_delivery;select * into strict q from commercial_work.request where id=d.request_id for update;
 if actor=q.requested_by or actor=d.submitted_by or p_units is null or p_units not between 0 and d.quantity or p_payable is null or p_payable<0 or (p_units=0 and p_payable<>0) or p_payable+(select coalesce(sum(a.payable),0) from commercial_work.acceptance a join commercial_work.delivery x on x.id=a.delivery_id where x.request_id=q.id)>q.amount then raise exception 'Independent acceptance and contract cap required';end if;
 insert into commercial_work.acceptance(delivery_id,accepted_units,payable,acceptance_ref,invoice_ref,actor) values(p_delivery,p_units,p_payable,btrim(p_acceptance),btrim(p_invoice),actor);
end $$;
create function public.commercial_confirm_payment(p_delivery uuid,p_amount bigint,p_provider text,p_evidence text,p_at timestamptz) returns void language plpgsql security definer set search_path='' as $$
declare actor uuid; a commercial_work.acceptance; q commercial_work.request;begin
 actor:=commercial_work.admin();if not commercial_work.allowed(actor,'payment') then raise insufficient_privilege;end if;
 select * into strict a from commercial_work.acceptance where delivery_id=p_delivery for update;select r.* into strict q from commercial_work.request r join commercial_work.delivery d on d.request_id=r.id where d.id=p_delivery;
 if actor=a.actor or actor=q.requested_by or p_amount is distinct from a.payable or p_amount<=0 or p_at is null or p_at<a.recorded_at or p_at>now() then raise exception 'Independent matched payment evidence required';end if;
 insert into commercial_work.payment(delivery_id,provider_ref,evidence_ref,amount,actor,confirmed_at) values(p_delivery,btrim(p_provider),btrim(p_evidence),p_amount,actor,p_at);
end $$;
-- Only department staff can inspect budget and pre-contract reviews; supplier sees own executed contracts.
create function public.commercial_workspace() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=auth.uid(); staff boolean;begin
 staff:=exists(select 1 from public.staff_roles s join auth.users u on u.id=s.user_id where s.user_id=actor and s.role='dept_admin' and u.email_confirmed_at is not null);
 if not staff and not exists(select 1 from auth.users u where u.id=actor and u.email_confirmed_at is not null and supply_work.active_role(actor) in ('creator','publisher')) then raise insufficient_privilege;end if;
 return jsonb_build_object('staff',staff,'scopes',case when staff then (select coalesce(jsonb_agg(scope),'[]'::jsonb) from commercial_work.delegation where user_id=actor and commercial_work.allowed(actor,scope)) else '[]'::jsonb end,
 'budgets',case when staff then (select coalesce(jsonb_agg(jsonb_build_object('id',b.id,'label',b.label,'ceiling',b.ceiling,'reserved',(select coalesce(sum(r.amount),0) from commercial_work.request r where r.budget_id=b.id and exists(select 1 from commercial_work.review v where v.request_id=r.id and v.kind in ('owner','routine'))))), '[]'::jsonb) from commercial_work.budget b where b.revoked_at is null and b.valid_until>now()) else '[]'::jsonb end,
 'offers',case when staff then (select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'revision',i.head,'title',v.title,'role',i.supplier_role,'fields',v.fields)), '[]'::jsonb) from supply_work.items i join supply_work.revisions v on v.item_id=i.id and v.revision=i.head where commercial_work.current_offer(i.id,i.head)) else '[]'::jsonb end,
 'cases',(select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'title',v.title,'stage',r.stage,'amount',r.amount,'quantity',r.quantity,'scope',r.scope,'revision',r.revision,'contract_ref',c.contract_ref,'notice_ref',c.notice_ref,'expires_at',r.expires_at,'final_kind',case when staff then commercial_work.final_kind(r.id) end,'mine',r.requested_by=actor,'reviews',case when staff then (select coalesce(jsonb_agg(kind),'[]'::jsonb) from commercial_work.review where request_id=r.id) else '[]'::jsonb end,'deliveries',(select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'subject',d.subject_ref,'quantity',d.quantity,'reference',d.delivery_ref,'accepted_units',a.accepted_units,'acceptance_ref',a.acceptance_ref,'payable',a.payable,'paid',p.amount,'confirmed_at',p.confirmed_at) order by d.submitted_at),'[]'::jsonb) from commercial_work.delivery d left join commercial_work.acceptance a on a.delivery_id=d.id left join commercial_work.payment p on p.delivery_id=d.id where d.request_id=r.id)) order by r.requested_at desc),'[]'::jsonb) from commercial_work.request r join supply_work.items i on i.id=r.item_id join supply_work.revisions v on v.item_id=r.item_id and v.revision=r.revision left join commercial_work.contract c on c.request_id=r.id where staff or (i.owner_id=actor and c.request_id is not null)));
end $$;
create function commercial_work.revoke_staff() returns trigger language plpgsql security definer set search_path='' as $$
begin update commercial_work.delegation set revoked_at=statement_timestamp() where user_id=old.user_id and revoked_at is null;return old;end $$;
create trigger commercial_staff_revocation after delete on public.staff_roles for each row execute function commercial_work.revoke_staff();
-- New inventory receipts must match exact independently inspected contract delivery.


revoke all on all functions in schema commercial_work from public,anon,authenticated,service_role;
revoke all on function public.commercial_create(uuid,uuid,integer,text,uuid,bigint,integer,boolean,text,timestamptz) from public,anon,authenticated,service_role;grant execute on function public.commercial_create(uuid,uuid,integer,text,uuid,bigint,integer,boolean,text,timestamptz) to authenticated;
revoke all on function public.commercial_review(uuid,text,text) from public,anon,authenticated,service_role;grant execute on function public.commercial_review(uuid,text,text) to authenticated;
revoke all on function public.commercial_record_contract(uuid,text,text) from public,anon,authenticated,service_role;grant execute on function public.commercial_record_contract(uuid,text,text) to authenticated;
revoke all on function public.commercial_submit_delivery(uuid,uuid,text,integer,text) from public,anon,authenticated,service_role;grant execute on function public.commercial_submit_delivery(uuid,uuid,text,integer,text) to authenticated;
revoke all on function public.commercial_accept(uuid,integer,bigint,text,text) from public,anon,authenticated,service_role;grant execute on function public.commercial_accept(uuid,integer,bigint,text,text) to authenticated;
revoke all on function public.commercial_confirm_payment(uuid,bigint,text,text,timestamptz) from public,anon,authenticated,service_role;grant execute on function public.commercial_confirm_payment(uuid,bigint,text,text,timestamptz) to authenticated;
revoke all on function public.commercial_workspace() from public,anon,authenticated,service_role;grant execute on function public.commercial_workspace() to authenticated;

create or replace function commercial_work.current_offer(p_item uuid,p_revision integer) returns boolean language sql stable security invoker set search_path='' as $$select commercial_work.qualified_title(p_item,p_revision) and exists(select 1 from commercial_work.print_quote q where q.item_id=p_item and q.revision=p_revision and q.valid_until>now())$$;
create or replace function public.commercial_create(p_id uuid,p_item uuid,p_revision integer,p_stage text,p_budget uuid,p_amount bigint,p_quantity integer,p_exclusive boolean,p_scope text,p_until timestamptz) returns uuid language plpgsql security definer set search_path='' as $$
declare actor_id uuid;i supply_work.items;v commercial_work.print_quote;b commercial_work.budget;begin
 actor_id:=commercial_work.admin();
 if p_id is null or p_stage is distinct from 'wholesale' or p_amount is null or p_amount not between 1 and 100000000000 or p_quantity is null or p_quantity not between 1 and 1000000 or p_exclusive is null or p_until is null or p_until<=now() or p_until>now()+interval '30 days' or length(btrim(coalesce(p_scope,''))) not between 1 and 2000 then raise exception 'Invalid print commitment';end if;
 select * into strict i from supply_work.items where id=p_item for update;
 select * into strict v from commercial_work.print_quote where item_id=p_item and revision=p_revision;
 select * into strict b from commercial_work.budget where id=p_budget for share;
 if not commercial_work.current_offer(p_item,p_revision) or i.owner_id=actor_id or b.revoked_at is not null or b.valid_until<p_until or v.valid_until<p_until or b.ceiling<p_amount or p_quantity>v.quantity or p_amount is distinct from v.unit_cost::bigint*p_quantity then raise exception 'Exact current quote and budget required';end if;
 if exists(select 1 from commercial_work.request q where q.item_id=p_item and q.stage=p_stage and commercial_work.cancellation_state(q.id) is distinct from 'cancelled') then raise exception 'Existing commitment requires reviewed cancellation or amendment';end if;
 insert into commercial_work.request(id,item_id,revision,stage,budget_id,amount,quantity,exclusive,scope,requested_by,expires_at) values(p_id,p_item,p_revision,p_stage,p_budget,p_amount,p_quantity,p_exclusive,btrim(p_scope),actor_id,p_until);return p_id;end $$;
create or replace function public.commercial_review(p_id uuid,p_kind text,p_evidence text) returns void language plpgsql security definer set search_path='' as $$
declare actor uuid; q commercial_work.request; b commercial_work.budget; reserved numeric;begin
 actor:=commercial_work.admin();
 if p_kind is null or p_kind not in ('rights','finance','owner','routine') or not commercial_work.allowed(actor,p_kind) or length(btrim(coalesce(p_evidence,''))) not between 1 and 300 then raise insufficient_privilege;end if;
 select * into strict q from commercial_work.request where id=p_id for update;perform 1 from supply_work.items where id=q.item_id for update;select * into strict b from commercial_work.budget where id=q.budget_id for update;
 if q.requested_by=actor or q.expires_at<=now() or b.revoked_at is not null or b.valid_until<=now() or not commercial_work.current_offer(q.item_id,q.revision) then raise exception 'Current independent review required';end if;
 if p_kind in ('owner','routine') then
 if exists(select 1 from commercial_work.request r where r.item_id=q.item_id and r.stage=q.stage and r.id<>q.id and exists(select 1 from commercial_work.review v where v.request_id=r.id and v.kind in ('owner','routine'))) then raise exception 'Prior commitment requires reviewed amendment';end if;
 if p_kind is distinct from commercial_work.final_kind(p_id) or (select count(*) from commercial_work.review v where v.request_id=p_id and v.kind in ('rights','finance') and commercial_work.allowed(v.actor,v.kind))<>2 then raise exception 'Independent rights and finance reviews required';end if;
 select coalesce(sum(r.amount),0) into reserved from commercial_work.request r where r.budget_id=b.id and exists(select 1 from commercial_work.review z where z.request_id=r.id and z.kind in ('owner','routine'));
 if reserved+q.amount>b.ceiling then raise exception 'Budget exhausted';end if;
 if q.stage in ('sample','bulk') and q.amount+(select coalesce(sum(r.amount),0) from commercial_work.request r where r.item_id=q.item_id and r.revision=q.revision and r.id<>q.id and exists(select 1 from commercial_work.review z where z.request_id=r.id and z.kind in ('owner','routine')))>(select (v.fields->>'price_centavos')::bigint from supply_work.revisions v where v.item_id=q.item_id and v.revision=q.revision) then raise exception 'Bid total exceeded';end if;
 end if;
 insert into commercial_work.review(request_id,kind,actor,evidence) values(p_id,p_kind,actor,btrim(p_evidence));
end $$;
create or replace function public.commercial_workspace() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=auth.uid(); staff boolean;begin
 staff:=exists(select 1 from public.staff_roles s join auth.users u on u.id=s.user_id where s.user_id=actor and s.role='dept_admin' and u.email_confirmed_at is not null);
 if not staff and not exists(select 1 from auth.users u where u.id=actor and u.email_confirmed_at is not null and supply_work.active_role(actor) in ('creator','publisher')) then raise insufficient_privilege;end if;
 return jsonb_build_object('staff',staff,'scopes',case when staff then (select coalesce(jsonb_agg(scope),'[]'::jsonb) from commercial_work.delegation where user_id=actor and commercial_work.allowed(actor,scope)) else '[]'::jsonb end,
 'budgets',case when staff then (select coalesce(jsonb_agg(jsonb_build_object('id',b.id,'label',b.label,'ceiling',b.ceiling,'reserved',(select coalesce(sum(r.amount),0) from commercial_work.request r where r.budget_id=b.id and exists(select 1 from commercial_work.review v where v.request_id=r.id and v.kind in ('owner','routine'))))), '[]'::jsonb) from commercial_work.budget b where b.revoked_at is null and b.valid_until>now()) else '[]'::jsonb end,
 'offers',case when staff then (select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'revision',i.head,'title',v.title,'role',i.supplier_role,'fields',v.fields)), '[]'::jsonb) from supply_work.items i join supply_work.revisions v on v.item_id=i.id and v.revision=i.head where commercial_work.current_offer(i.id,i.head)) else '[]'::jsonb end,
 'cases',(select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'title',v.title,'stage',r.stage,'amount',r.amount,'quantity',r.quantity,'scope',r.scope,'revision',r.revision,'contract_ref',c.contract_ref,'notice_ref',c.notice_ref,'expires_at',r.expires_at,'final_kind',case when staff then commercial_work.final_kind(r.id) end,'mine',r.requested_by=actor,'current_authorization',case when staff then r.expires_at>now() and commercial_work.current_offer(r.item_id,r.revision) and commercial_work.current_reviews(r.id) and exists(select 1 from commercial_work.budget b where b.id=r.budget_id and b.revoked_at is null and b.valid_until>now()) else false end,'reviews',case when staff then (select coalesce(jsonb_agg(kind),'[]'::jsonb) from commercial_work.review where request_id=r.id) else '[]'::jsonb end,'deliveries',(select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'subject',d.subject_ref,'quantity',d.quantity,'reference',d.delivery_ref,'accepted_units',a.accepted_units,'acceptance_ref',a.acceptance_ref,'payable',a.payable,'paid',p.amount,'confirmed_at',p.confirmed_at) order by d.submitted_at),'[]'::jsonb) from commercial_work.delivery d left join commercial_work.acceptance a on a.delivery_id=d.id left join commercial_work.payment p on p.delivery_id=d.id where d.request_id=r.id)) order by r.requested_at desc),'[]'::jsonb) from commercial_work.request r join supply_work.items i on i.id=r.item_id join supply_work.revisions v on v.item_id=r.item_id and v.revision=r.revision left join commercial_work.contract c on c.request_id=r.id where staff or (i.owner_id=actor and c.request_id is not null)));
end $$;
create or replace function commercial_work.revoke_staff() returns trigger language plpgsql security definer set search_path='' as $$
begin if tg_op='UPDATE' and new.role is not distinct from old.role and new.created_at is not distinct from old.created_at then return new;end if;update commercial_work.delegation set revoked_at=statement_timestamp() where user_id=old.user_id and revoked_at is null;if tg_op='UPDATE' then return new;end if;return old;end $$;
drop trigger commercial_staff_revocation on public.staff_roles;create trigger commercial_staff_revocation after delete or update on public.staff_roles for each row execute function commercial_work.revoke_staff();

revoke all on all functions in schema commercial_work from public,anon,authenticated,service_role;
-- Small-team control: duties are scopes, not unique persons. Keep per-kind immutable review.
alter table commercial_work.review drop constraint review_request_id_actor_key;
create table commercial_work.payment_execution(
 delivery_id uuid primary key references commercial_work.acceptance,
 executed_by uuid not null, provider_ref text not null unique check(length(btrim(provider_ref)) between 1 and 300),
 amount bigint not null check(amount>0), executed_at timestamptz not null,
 execution_ref text not null check(length(btrim(execution_ref)) between 1 and 300),
 recorded_at timestamptz not null default statement_timestamp()
);
alter table commercial_work.payment_execution enable row level security;
revoke all on commercial_work.payment_execution from public,anon,authenticated,service_role;
create function public.commercial_record_execution(p_delivery uuid,p_amount bigint,p_provider text,p_evidence text,p_at timestamptz) returns void
language plpgsql security definer set search_path='' as $$
declare actor uuid; a commercial_work.acceptance; q commercial_work.request;
begin
 actor:=commercial_work.admin();if not commercial_work.allowed(actor,'payment') then raise insufficient_privilege;end if;
 select * into strict a from commercial_work.acceptance where delivery_id=p_delivery for update;
 select r.* into strict q from commercial_work.request r join commercial_work.delivery d on d.request_id=r.id where d.id=p_delivery;
 if actor=q.requested_by or p_amount is distinct from a.payable or p_amount<=0 or p_at is null or p_at<a.recorded_at or p_at>now() or exists(select 1 from commercial_work.payment where delivery_id=p_delivery) then raise exception 'Matched external execution required';end if;
 insert into commercial_work.payment_execution(delivery_id,executed_by,provider_ref,amount,executed_at,execution_ref) values(p_delivery,actor,btrim(p_provider),p_amount,p_at,btrim(p_evidence));
end $$;
revoke all on function public.commercial_record_execution(uuid,bigint,text,text,timestamptz) from public,anon,authenticated,service_role;
grant execute on function public.commercial_record_execution(uuid,bigint,text,text,timestamptz) to authenticated;
create or replace function public.commercial_review(p_id uuid,p_kind text,p_evidence text) returns void language plpgsql security definer set search_path='' as $$
declare actor uuid; q commercial_work.request; b commercial_work.budget; reserved numeric;begin
 actor:=commercial_work.admin();
 if p_kind is null or p_kind not in ('rights','finance','owner','routine') or not commercial_work.allowed(actor,p_kind) or length(btrim(coalesce(p_evidence,''))) not between 1 and 300 then raise insufficient_privilege;end if;
 select * into strict q from commercial_work.request where id=p_id for update;perform 1 from supply_work.items where id=q.item_id for update;select * into strict b from commercial_work.budget where id=q.budget_id for update;
 if q.requested_by=actor or q.expires_at<=now() or b.revoked_at is not null or b.valid_until<=now() or not commercial_work.current_offer(q.item_id,q.revision) then raise exception 'Current independent review required';end if;
 if p_kind='owner' and exists(select 1 from commercial_work.review v where v.request_id=p_id and v.kind in ('rights','finance') and v.actor=actor) then raise exception 'Owner approval must be separate from supporting reviews';end if;
 if p_kind in ('rights','finance') and exists(select 1 from commercial_work.review v where v.request_id=p_id and v.kind='owner' and v.actor=actor) then raise exception 'Owner approval must be separate from supporting reviews';end if;
 if p_kind in ('owner','routine') then
 if exists(select 1 from commercial_work.request r where r.item_id=q.item_id and r.stage=q.stage and r.id<>q.id and exists(select 1 from commercial_work.review v where v.request_id=r.id and v.kind in ('owner','routine'))) then raise exception 'Prior commitment requires reviewed amendment';end if;
 if p_kind is distinct from commercial_work.final_kind(p_id) or (select count(*) from commercial_work.review v where v.request_id=p_id and v.kind in ('rights','finance') and commercial_work.allowed(v.actor,v.kind))<>2 then raise exception 'Independent rights and finance reviews required';end if;
 select coalesce(sum(r.amount),0) into reserved from commercial_work.request r where r.budget_id=b.id and exists(select 1 from commercial_work.review z where z.request_id=r.id and z.kind in ('owner','routine'));
 if reserved+q.amount>b.ceiling then raise exception 'Budget exhausted';end if;
 if q.stage in ('sample','bulk') and q.amount+(select coalesce(sum(r.amount),0) from commercial_work.request r where r.item_id=q.item_id and r.revision=q.revision and r.id<>q.id and exists(select 1 from commercial_work.review z where z.request_id=r.id and z.kind in ('owner','routine')))>(select (v.fields->>'price_centavos')::bigint from supply_work.revisions v where v.item_id=q.item_id and v.revision=q.revision) then raise exception 'Bid total exceeded';end if;
 end if;
 insert into commercial_work.review(request_id,kind,actor,evidence) values(p_id,p_kind,actor,btrim(p_evidence));
end $$;
create or replace function public.commercial_confirm_payment(p_delivery uuid,p_amount bigint,p_provider text,p_evidence text,p_at timestamptz) returns void language plpgsql security definer set search_path='' as $$
declare actor uuid; a commercial_work.acceptance; q commercial_work.request; e commercial_work.payment_execution;begin
 actor:=commercial_work.admin();if not commercial_work.allowed(actor,'payment') then raise insufficient_privilege;end if;
 select * into strict a from commercial_work.acceptance where delivery_id=p_delivery for update;select r.* into strict q from commercial_work.request r join commercial_work.delivery d on d.request_id=r.id where d.id=p_delivery;
 select * into strict e from commercial_work.payment_execution where delivery_id=p_delivery;
 if actor=a.actor or actor=e.executed_by or p_provider is distinct from e.provider_ref or p_at is distinct from e.executed_at or p_amount is distinct from e.amount or p_amount is distinct from a.payable or p_amount<=0 or p_at is null or p_at<a.recorded_at or p_at>now() then raise exception 'Independent matched payment evidence required';end if;
 insert into commercial_work.payment(delivery_id,provider_ref,evidence_ref,amount,actor,confirmed_at) values(p_delivery,btrim(p_provider),btrim(p_evidence),p_amount,actor,p_at);
end $$;
create or replace function public.commercial_workspace() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=auth.uid(); staff boolean;begin
 staff:=exists(select 1 from public.staff_roles s join auth.users u on u.id=s.user_id where s.user_id=actor and s.role='dept_admin' and u.email_confirmed_at is not null);
 if not staff and not exists(select 1 from auth.users u where u.id=actor and u.email_confirmed_at is not null and supply_work.active_role(actor) in ('creator','publisher')) then raise insufficient_privilege;end if;
 return jsonb_build_object('staff',staff,'scopes',case when staff then (select coalesce(jsonb_agg(scope),'[]'::jsonb) from commercial_work.delegation where user_id=actor and commercial_work.allowed(actor,scope)) else '[]'::jsonb end,
 'budgets',case when staff then (select coalesce(jsonb_agg(jsonb_build_object('id',b.id,'label',b.label,'ceiling',b.ceiling,'reserved',(select coalesce(sum(r.amount),0) from commercial_work.request r where r.budget_id=b.id and exists(select 1 from commercial_work.review v where v.request_id=r.id and v.kind in ('owner','routine'))))), '[]'::jsonb) from commercial_work.budget b where b.revoked_at is null and b.valid_until>now()) else '[]'::jsonb end,
 'offers',case when staff then (select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'revision',i.head,'title',v.title,'role',i.supplier_role,'fields',v.fields)), '[]'::jsonb) from supply_work.items i join supply_work.revisions v on v.item_id=i.id and v.revision=i.head where commercial_work.current_offer(i.id,i.head)) else '[]'::jsonb end,
 'cases',(select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'title',v.title,'stage',r.stage,'amount',r.amount,'quantity',r.quantity,'scope',r.scope,'revision',r.revision,'contract_ref',c.contract_ref,'notice_ref',c.notice_ref,'expires_at',r.expires_at,'final_kind',case when staff then commercial_work.final_kind(r.id) end,'mine',r.requested_by=actor,'current_authorization',case when staff then r.expires_at>now() and commercial_work.current_offer(r.item_id,r.revision) and commercial_work.current_reviews(r.id) and exists(select 1 from commercial_work.budget b where b.id=r.budget_id and b.revoked_at is null and b.valid_until>now()) else false end,'my_reviews',case when staff then (select coalesce(jsonb_agg(kind),'[]'::jsonb) from commercial_work.review where request_id=r.id and commercial_work.review.actor=auth.uid()) else '[]'::jsonb end,'reviews',case when staff then (select coalesce(jsonb_agg(kind),'[]'::jsonb) from commercial_work.review where request_id=r.id) else '[]'::jsonb end,'deliveries',(select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'subject',d.subject_ref,'quantity',d.quantity,'reference',d.delivery_ref,'accepted_units',a.accepted_units,'acceptance_ref',a.acceptance_ref,'payable',a.payable,'paid',p.amount,'confirmed_at',p.confirmed_at,'execution_recorded',e.delivery_id is not null,'executed_by_me',case when staff then e.executed_by=auth.uid() else false end,'accepted_by_me',case when staff then a.actor=auth.uid() else false end) order by d.submitted_at),'[]'::jsonb) from commercial_work.delivery d left join commercial_work.acceptance a on a.delivery_id=d.id left join commercial_work.payment p on p.delivery_id=d.id left join commercial_work.payment_execution e on e.delivery_id=d.id where d.request_id=r.id)) order by r.requested_at desc),'[]'::jsonb) from commercial_work.request r join supply_work.items i on i.id=r.item_id join supply_work.revisions v on v.item_id=r.item_id and v.revision=r.revision left join commercial_work.contract c on c.request_id=r.id where staff or (i.owner_id=actor and c.request_id is not null)));
end $$;

create or replace function public.commercial_review(p_id uuid,p_kind text,p_evidence text) returns void language plpgsql security definer set search_path='' as $$
declare reviewer_id uuid; q commercial_work.request; b commercial_work.budget; reserved numeric;begin
 reviewer_id:=commercial_work.admin();
 if p_kind is null or p_kind not in ('rights','finance','owner','routine') or not commercial_work.allowed(reviewer_id,p_kind) or length(btrim(coalesce(p_evidence,''))) not between 1 and 300 then raise insufficient_privilege;end if;
 select * into strict q from commercial_work.request where id=p_id for update;perform 1 from supply_work.items where id=q.item_id for update;select * into strict b from commercial_work.budget where id=q.budget_id for update;
 if q.requested_by=reviewer_id or q.expires_at<=now() or b.revoked_at is not null or b.valid_until<=now() or not commercial_work.current_offer(q.item_id,q.revision) then raise exception 'Current independent review required';end if;
 if p_kind='owner' and exists(select 1 from commercial_work.review v where v.request_id=p_id and v.kind in ('rights','finance') and v.actor=reviewer_id) then raise exception 'Owner approval must be separate from supporting reviews';end if;
 if p_kind in ('rights','finance') and exists(select 1 from commercial_work.review v where v.request_id=p_id and v.kind='owner' and v.actor=reviewer_id) then raise exception 'Owner approval must be separate from supporting reviews';end if;
 if p_kind in ('owner','routine') then
 if exists(select 1 from commercial_work.request r where r.item_id=q.item_id and r.stage=q.stage and r.id<>q.id and exists(select 1 from commercial_work.review v where v.request_id=r.id and v.kind in ('owner','routine'))) then raise exception 'Prior commitment requires reviewed amendment';end if;
 if p_kind is distinct from commercial_work.final_kind(p_id) or (select count(*) from commercial_work.review v where v.request_id=p_id and v.kind in ('rights','finance') and commercial_work.allowed(v.actor,v.kind))<>2 then raise exception 'Independent rights and finance reviews required';end if;
 select coalesce(sum(r.amount),0) into reserved from commercial_work.request r where r.budget_id=b.id and exists(select 1 from commercial_work.review z where z.request_id=r.id and z.kind in ('owner','routine'));
 if reserved+q.amount>b.ceiling then raise exception 'Budget exhausted';end if;
 if q.stage in ('sample','bulk') and q.amount+(select coalesce(sum(r.amount),0) from commercial_work.request r where r.item_id=q.item_id and r.revision=q.revision and r.id<>q.id and exists(select 1 from commercial_work.review z where z.request_id=r.id and z.kind in ('owner','routine')))>(select (v.fields->>'price_centavos')::bigint from supply_work.revisions v where v.item_id=q.item_id and v.revision=q.revision) then raise exception 'Bid total exceeded';end if;
 end if;
 insert into commercial_work.review(request_id,kind,actor,evidence) values(p_id,p_kind,reviewer_id,btrim(p_evidence));
end $$;
-- Central Owner decision, separate from any local staff identity or generic delegation.
create schema owner_finance;
revoke all on schema owner_finance from public,anon,authenticated,service_role;
create table owner_finance.submission(request_id uuid primary key references commercial_work.request,packet jsonb not null,digest text not null,submitted_at timestamptz not null default statement_timestamp());
create table owner_finance.receipt(id uuid primary key,command_digest text not null,kind text not null check(kind in ('budget','decision')),result text not null check(result in ('applied','rejected')),recorded_at timestamptz not null default statement_timestamp());
create table owner_finance.decision(request_id uuid primary key references owner_finance.submission,command_id uuid not null unique,submission_digest text not null,owner_id uuid not null,owner_ref text not null,decision_ref text not null,approved boolean not null,valid_until timestamptz not null,recorded_at timestamptz not null default statement_timestamp());
alter table owner_finance.submission enable row level security;
alter table owner_finance.receipt enable row level security;
alter table owner_finance.decision enable row level security;
revoke all on all tables in schema owner_finance from public,anon,authenticated,service_role;
create function owner_finance.digest(p jsonb) returns text language sql immutable set search_path='' as $$select encode(sha256(convert_to(p::text,'UTF8')),'hex')$$;
create function owner_finance.email_digest(p text) returns text language sql immutable set search_path='' as $$select encode(sha256(convert_to(lower(btrim(p)),'UTF8')),'hex')$$;
create function owner_finance.packet(p_id uuid) returns jsonb language sql stable security invoker set search_path='' set timezone='UTC' as $$
select jsonb_build_object('id',q.id,'item_id',q.item_id,'revision',q.revision,'title',v.title,'offer_digest',owner_finance.digest(v.fields),'stage',q.stage,'budget_id',b.id,'budget_label',b.label,'budget_ceiling',b.ceiling,'amount',q.amount,'quantity',q.quantity,'exclusive',q.exclusive,'scope',q.scope,'expires_at',q.expires_at,'requester',owner_finance.email_digest(u.email),'reviews',(select jsonb_agg(jsonb_build_object('kind',x.kind,'reviewer',owner_finance.email_digest(au.email),'evidence',x.evidence,'recorded_at',x.recorded_at) order by x.kind) from commercial_work.review x join auth.users au on au.id=x.actor where x.request_id=q.id and x.kind in ('rights','finance')))
from commercial_work.request q join commercial_work.budget b on b.id=q.budget_id join supply_work.revisions v on v.item_id=q.item_id and v.revision=q.revision join auth.users u on u.id=q.requested_by join public.staff_roles s on s.user_id=q.requested_by and s.role='dept_admin'
where q.id=p_id and u.email_confirmed_at is not null and u.email is not null and q.expires_at>now() and b.revoked_at is null and b.valid_until>=q.expires_at and commercial_work.final_kind(q.id)='owner' and commercial_work.current_offer(q.item_id,q.revision)
and (select count(*) from commercial_work.review x join auth.users au on au.id=x.actor where x.request_id=q.id and x.kind in ('rights','finance') and x.actor<>q.requested_by and au.email is not null and commercial_work.allowed(x.actor,x.kind))=2
$$;
create function public.commercial_submit_owner(p_id uuid) returns void language plpgsql security definer set search_path='' set timezone='UTC' as $$
declare actor_id uuid; q commercial_work.request; body jsonb;
begin
 actor_id:=commercial_work.admin();perform pg_advisory_xact_lock(395226,31);
 select * into strict q from commercial_work.request where id=p_id for update;
 if q.requested_by<>actor_id or exists(select 1 from commercial_work.contract where request_id=p_id) then raise insufficient_privilege;end if;
 body:=owner_finance.packet(p_id);
 if body is null then raise exception 'Current rights and finance evidence required';end if;
 if (select count(*) from owner_finance.submission x join commercial_work.request a on a.id=x.request_id where a.expires_at>now() and not exists(select 1 from owner_finance.decision d where d.request_id=x.request_id))>=50 then raise exception 'Owner queue capacity reached';end if;
 insert into owner_finance.submission(request_id,packet,digest) values(p_id,body,owner_finance.digest(body)) on conflict(request_id) do nothing;
 if not exists(select 1 from owner_finance.submission x where x.request_id=p_id and x.digest=owner_finance.digest(body)) then raise exception 'Reviewed revision changed';end if;
end $$;
create function owner_finance.apply_command(p jsonb) returns jsonb language plpgsql security invoker set search_path='' set timezone='UTC' as $$
declare k uuid; kind_name text; fp text; prior owner_finance.receipt; result_name text:='rejected'; q commercial_work.request; b commercial_work.budget; sub owner_finance.submission; body jsonb; until_at timestamptz; deadline timestamptz; owner_id uuid; owner_ref text; decision_ref text; own_hash text; approved_flag boolean; reserved numeric; group_ref text; budget_label text; amount_value bigint; target_id uuid;
begin
 k:=(p->>'id')::uuid;kind_name:=p->>'kind';deadline:=(p->>'apply_by')::timestamptz;owner_id:=(p->>'owner_id')::uuid;owner_ref:=p->>'owner_ref';decision_ref:=p->>'decision_ref';until_at:=(p->>'valid_until')::timestamptz;
 if k is null or kind_name is null or kind_name not in ('budget','decision') or owner_id is null or deadline is null or until_at is null or length(btrim(coalesce(owner_ref,''))) not between 1 and 200 or length(btrim(coalesce(decision_ref,''))) not between 1 and 200 then raise exception 'Invalid financial command';end if;
 if kind_name='budget' then
 if not(p ?& array['id','kind','apply_by','owner_id','owner_ref','decision_ref','valid_until','related_ref','label','ceiling']) or p-array['id','kind','apply_by','owner_id','owner_ref','decision_ref','valid_until','related_ref','label','ceiling']<>'{}'::jsonb then raise exception 'Invalid budget command';end if;
 else
 if not(p ?& array['id','kind','apply_by','owner_id','owner_ref','decision_ref','valid_until','request_id','submission_digest','owner_email_digest','approved']) or p-array['id','kind','apply_by','owner_id','owner_ref','decision_ref','valid_until','request_id','submission_digest','owner_email_digest','approved']<>'{}'::jsonb or jsonb_typeof(p->'approved') is distinct from 'boolean' then raise exception 'Invalid decision command';end if;end if;
 fp:=owner_finance.digest(p);perform pg_advisory_xact_lock(395226,31);
 select * into prior from owner_finance.receipt where id=k;
 if found then if prior.command_digest<>fp then raise exception 'Conflicting command';end if;return jsonb_build_object('id',k,'digest',fp,'result',prior.result,'recorded_at',prior.recorded_at);end if;
 if deadline>now() and deadline<=now()+interval '10 minutes' and until_at>now() then
 if kind_name='budget' then
 group_ref:=btrim(p->>'related_ref');budget_label:=btrim(p->>'label');amount_value:=(p->>'ceiling')::bigint;
 if length(group_ref) between 1 and 200 and length(budget_label) between 1 and 160 and amount_value between 1 and 100000000000 and until_at<=now()+interval '90 days' then
 insert into commercial_work.budget(id,related_ref,label,ceiling,owner_evidence,valid_until) values(k,group_ref,budget_label,amount_value,'HQ:'||k::text||':'||decision_ref,until_at) on conflict do nothing;
 if found then result_name:='applied';end if;end if;
 else
 target_id:=(p->>'request_id')::uuid;own_hash:=p->>'owner_email_digest';approved_flag:=(p->>'approved')::boolean;
 select * into q from commercial_work.request where id=target_id for update;
 if found then
 perform 1 from supply_work.items where id=q.item_id for update;
 select * into strict b from commercial_work.budget where id=q.budget_id for update;
 select * into sub from owner_finance.submission where request_id=q.id;
 body:=owner_finance.packet(q.id);
 if sub.request_id is not null and body is not null and sub.digest=owner_finance.digest(body) and sub.digest=p->>'submission_digest' and own_hash ~ '^[a-f0-9]{64}$' and own_hash<>body->>'requester' and not exists(select 1 from jsonb_array_elements(body->'reviews') j where j->>'reviewer'=own_hash) and until_at<=q.expires_at and until_at<=now()+interval '24 hours' and not exists(select 1 from owner_finance.decision where request_id=q.id) and not exists(select 1 from commercial_work.review where request_id=q.id and kind in ('owner','routine')) then
 select coalesce(sum(r.amount),0) into reserved from commercial_work.request r where r.budget_id=b.id and exists(select 1 from commercial_work.review z where z.request_id=r.id and z.kind in ('owner','routine'));
 if not approved_flag or (reserved+q.amount<=b.ceiling and not exists(select 1 from commercial_work.request r where r.item_id=q.item_id and r.stage=q.stage and r.id<>q.id and exists(select 1 from commercial_work.review z where z.request_id=r.id and z.kind in ('owner','routine'))) and (q.stage not in ('sample','bulk') or q.amount+(select coalesce(sum(r.amount),0) from commercial_work.request r where r.item_id=q.item_id and r.revision=q.revision and r.id<>q.id and exists(select 1 from commercial_work.review z where z.request_id=r.id and z.kind in ('owner','routine')))<=(select (v.fields->>'price_centavos')::bigint from supply_work.revisions v where v.item_id=q.item_id and v.revision=q.revision))) then
 insert into owner_finance.decision(request_id,command_id,submission_digest,owner_id,owner_ref,decision_ref,approved,valid_until) values(q.id,k,sub.digest,owner_id,owner_ref,decision_ref,approved_flag,until_at);
 if approved_flag then insert into commercial_work.review(request_id,kind,actor,evidence) values(q.id,'owner',owner_id,'HQ:'||k::text||':'||decision_ref);end if;
 result_name:='applied';end if;end if;end if;
 end if;end if;
 insert into owner_finance.receipt(id,command_digest,kind,result) values(k,fp,kind_name,result_name) returning * into prior;
 return jsonb_build_object('id',k,'digest',fp,'result',prior.result,'recorded_at',prior.recorded_at);
end $$;
create or replace function commercial_work.current_reviews(p_id uuid) returns boolean language sql stable security invoker set search_path='' set timezone='UTC' as $$
select case when commercial_work.final_kind(p_id)='owner' then
 exists(select 1 from owner_finance.decision d join commercial_work.review r on r.request_id=d.request_id and r.kind='owner' and r.actor=d.owner_id where d.request_id=p_id and d.approved and d.valid_until>now() and d.submission_digest=owner_finance.digest(owner_finance.packet(p_id)))
 else coalesce((select count(*)=3 and bool_and(commercial_work.allowed(v.actor,v.kind)) from commercial_work.review v where v.request_id=p_id and v.kind in ('rights','finance','routine')),false) end
$$;
create or replace function public.commercial_review(p_id uuid,p_kind text,p_evidence text) returns void language plpgsql security definer set search_path='' as $$
declare reviewer_id uuid; q commercial_work.request; b commercial_work.budget; reserved numeric;begin
 reviewer_id:=commercial_work.admin();
 if p_kind is null or p_kind not in ('rights','finance','routine') or not commercial_work.allowed(reviewer_id,p_kind) or length(btrim(coalesce(p_evidence,''))) not between 1 and 300 then raise insufficient_privilege;end if;
 select * into strict q from commercial_work.request where id=p_id for update;perform 1 from supply_work.items where id=q.item_id for update;select * into strict b from commercial_work.budget where id=q.budget_id for update;
 if q.requested_by=reviewer_id or q.expires_at<=now() or b.revoked_at is not null or b.valid_until<=now() or not commercial_work.current_offer(q.item_id,q.revision) then raise exception 'Current independent review required';end if;
 if p_kind='owner' and exists(select 1 from commercial_work.review v where v.request_id=p_id and v.kind in ('rights','finance') and v.actor=reviewer_id) then raise exception 'Owner approval must be separate from supporting reviews';end if;
 if p_kind in ('rights','finance') and exists(select 1 from commercial_work.review v where v.request_id=p_id and v.kind='owner' and v.actor=reviewer_id) then raise exception 'Owner approval must be separate from supporting reviews';end if;
 if p_kind in ('owner','routine') then
 if exists(select 1 from commercial_work.request r where r.item_id=q.item_id and r.stage=q.stage and r.id<>q.id and exists(select 1 from commercial_work.review v where v.request_id=r.id and v.kind in ('owner','routine'))) then raise exception 'Prior commitment requires reviewed amendment';end if;
 if p_kind is distinct from commercial_work.final_kind(p_id) or (select count(*) from commercial_work.review v where v.request_id=p_id and v.kind in ('rights','finance') and commercial_work.allowed(v.actor,v.kind))<>2 then raise exception 'Independent rights and finance reviews required';end if;
 select coalesce(sum(r.amount),0) into reserved from commercial_work.request r where r.budget_id=b.id and exists(select 1 from commercial_work.review z where z.request_id=r.id and z.kind in ('owner','routine'));
 if reserved+q.amount>b.ceiling then raise exception 'Budget exhausted';end if;
 if q.stage in ('sample','bulk') and q.amount+(select coalesce(sum(r.amount),0) from commercial_work.request r where r.item_id=q.item_id and r.revision=q.revision and r.id<>q.id and exists(select 1 from commercial_work.review z where z.request_id=r.id and z.kind in ('owner','routine')))>(select (v.fields->>'price_centavos')::bigint from supply_work.revisions v where v.item_id=q.item_id and v.revision=q.revision) then raise exception 'Bid total exceeded';end if;
 end if;
 insert into commercial_work.review(request_id,kind,actor,evidence) values(p_id,p_kind,reviewer_id,btrim(p_evidence));
end $$;
create function public.department_owner_exchange(p_project text,p_payload jsonb,p_expires bigint,p_signature text) returns jsonb language plpgsql strict security definer set search_path='' set timezone='UTC' as $$
declare k bytea;msg text;ts timestamptz;receipt_data jsonb:='null'::jsonb;rows_data jsonb;epoch_now bigint:=floor(extract(epoch from statement_timestamp()))::bigint;
begin
 if p_project<>'tmqtsurxfkbftnijxxot' or p_signature !~ '^[0-9a-f]{128}$' or p_expires<=epoch_now or p_expires>epoch_now+120 or octet_length(p_payload::text)>10000 then return null;end if;
 select verify_key into k from department_transport.hq_verifier where project_ref=p_project;
 if not found then return null;end if;
 msg:=concat_ws('|','loxada-owner-finance-v1',p_project,owner_finance.digest(p_payload),p_expires);
 if not pgsodium.crypto_sign_verify_detached(decode(p_signature,'hex'),convert_to(msg,'UTF8'),k) then return null;end if;
 if jsonb_typeof(p_payload) is distinct from 'object' or not(p_payload ?& array['checked_at','command']) or p_payload-array['checked_at','command']<>'{}'::jsonb then raise exception 'Invalid envelope';end if;
 ts:=(p_payload->>'checked_at')::timestamptz;
 if ts is null or ts<statement_timestamp()-interval '120 seconds' or ts>statement_timestamp()+interval '10 seconds' then raise exception 'Stale envelope';end if;
 if p_payload->'command'<>'null'::jsonb then receipt_data:=owner_finance.apply_command(p_payload->'command');end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',s.request_id,'digest',s.digest,'packet',s.packet) order by s.submitted_at),'[]'::jsonb) into rows_data from owner_finance.submission s where not exists(select 1 from owner_finance.decision d where d.request_id=s.request_id) and s.digest=owner_finance.digest(owner_finance.packet(s.request_id));
 return jsonb_build_object('version',1,'project',p_project,'checked_at',ts,'receipt',receipt_data,'cases',rows_data);
end $$;
create function public.commercial_owner_status() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin perform commercial_work.admin();
 return (select coalesce(jsonb_agg(jsonb_build_object('id',s.request_id,'state',case when d.request_id is not null then case when d.approved then 'approved' else 'declined' end when s.digest=owner_finance.digest(owner_finance.packet(s.request_id)) then 'submitted' else 'stale' end,'valid_until',d.valid_until,'decision_ref',d.decision_ref)),'[]'::jsonb) from owner_finance.submission s left join owner_finance.decision d on d.request_id=s.request_id);
end $$;
revoke all on all functions in schema owner_finance from public,anon,authenticated,service_role;
revoke all on function public.commercial_submit_owner(uuid),public.commercial_owner_status(),public.department_owner_exchange(text,jsonb,bigint,text) from public,anon,authenticated,service_role;
grant execute on function public.commercial_submit_owner(uuid),public.commercial_owner_status() to authenticated;
grant execute on function public.department_owner_exchange(text,jsonb,bigint,text) to anon;

-- Reviewed pre-contract cancellation. Never erase original reviews, contracts or payment evidence.
create table commercial_work.cancellation_request(id uuid primary key,request_id uuid not null references commercial_work.request,requester uuid not null,reason text not null check(length(btrim(reason)) between 1 and 400),evidence text not null check(length(btrim(evidence)) between 1 and 300),recorded_at timestamptz not null default statement_timestamp());
create table commercial_work.cancellation_resolution(cancel_id uuid primary key references commercial_work.cancellation_request,reviewer uuid not null,outcome text not null check(outcome in ('cancelled','retained')),evidence text not null check(length(btrim(evidence)) between 1 and 300),recorded_at timestamptz not null default statement_timestamp());
alter table commercial_work.cancellation_request enable row level security;
alter table commercial_work.cancellation_resolution enable row level security;
revoke all on commercial_work.cancellation_request,commercial_work.cancellation_resolution from public,anon,authenticated,service_role;
create index commercial_cancellation_request_idx on commercial_work.cancellation_request(request_id);
create function commercial_work.cancellation_state(p_id uuid) returns text language sql stable security invoker set search_path='' as $$
select case when exists(select 1 from commercial_work.cancellation_request c join commercial_work.cancellation_resolution z on z.cancel_id=c.id where c.request_id=p_id and z.outcome='cancelled') then 'cancelled'
when exists(select 1 from commercial_work.cancellation_request c where c.request_id=p_id and not exists(select 1 from commercial_work.cancellation_resolution z where z.cancel_id=c.id)) then 'pending' else null end
$$;
create function commercial_work.reserved(p_id uuid) returns boolean language sql stable security invoker set search_path='' as $$
select commercial_work.cancellation_state(p_id) is distinct from 'cancelled' and exists(select 1 from commercial_work.review v where v.request_id=p_id and v.kind in ('owner','routine'))
$$;
-- Keep same-stage uniqueness through serialized item lock; a reviewed cancelled request can be replaced.
alter table commercial_work.request drop constraint request_item_id_revision_stage_key;
create index commercial_request_item_stage_idx on commercial_work.request(item_id,stage);
create function public.commercial_request_cancel(p_id uuid,p_request uuid,p_reason text,p_evidence text) returns uuid language plpgsql security definer set search_path='' as $$
declare actor_id uuid;q commercial_work.request;
begin
 actor_id:=commercial_work.admin();select * into strict q from commercial_work.request where id=p_request for update;
 if actor_id<>q.requested_by or exists(select 1 from commercial_work.contract where request_id=p_request) then raise insufficient_privilege;end if;
 if p_id is null or commercial_work.cancellation_state(p_request) is not null or length(btrim(coalesce(p_reason,''))) not between 1 and 400 or length(btrim(coalesce(p_evidence,''))) not between 1 and 300 then raise exception 'Current cancellation evidence required';end if;
 insert into commercial_work.cancellation_request(id,request_id,requester,reason,evidence) values(p_id,p_request,actor_id,btrim(p_reason),btrim(p_evidence));return p_id;
end $$;
create function public.commercial_review_cancel(p_cancel uuid,p_outcome text,p_evidence text) returns void language plpgsql security definer set search_path='' as $$
declare actor_id uuid;c commercial_work.cancellation_request;q commercial_work.request;
begin
 actor_id:=commercial_work.admin();if not commercial_work.allowed(actor_id,'finance') then raise insufficient_privilege;end if;
 select * into strict c from commercial_work.cancellation_request where id=p_cancel;
 select * into strict q from commercial_work.request where id=c.request_id for update;
 perform 1 from supply_work.items where id=q.item_id for update;
 perform 1 from commercial_work.budget where id=q.budget_id for update;
 if actor_id=c.requester or actor_id=q.requested_by or exists(select 1 from commercial_work.contract where request_id=q.id) then raise insufficient_privilege;end if;
 if p_outcome is null or p_outcome not in ('cancelled','retained') or commercial_work.cancellation_state(q.id) is distinct from 'pending' or exists(select 1 from commercial_work.cancellation_resolution where cancel_id=p_cancel) or length(btrim(coalesce(p_evidence,''))) not between 1 and 300 then raise exception 'Current independent review required';end if;
 insert into commercial_work.cancellation_resolution(cancel_id,reviewer,outcome,evidence) values(p_cancel,actor_id,p_outcome,btrim(p_evidence));
end $$;
create function public.commercial_cancellation_status() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare viewer uuid;begin viewer:=commercial_work.admin();
return (select coalesce(jsonb_agg(jsonb_build_object('request_id',c.request_id,'id',c.id,'reason',c.reason,'evidence',c.evidence,'recorded_at',c.recorded_at,'state',coalesce(z.outcome,'pending'),'review_evidence',z.evidence,'reviewed_at',z.recorded_at,'can_review',viewer<>c.requester and commercial_work.allowed(viewer,'finance')) order by c.recorded_at desc),'[]'::jsonb) from commercial_work.cancellation_request c left join commercial_work.cancellation_resolution z on z.cancel_id=c.id);
end $$;
create or replace function public.commercial_create(p_id uuid,p_item uuid,p_revision integer,p_stage text,p_budget uuid,p_amount bigint,p_quantity integer,p_exclusive boolean,p_scope text,p_until timestamptz) returns uuid language plpgsql security definer set search_path='' as $$
declare actor_id uuid;i supply_work.items;v commercial_work.print_quote;b commercial_work.budget;begin
 actor_id:=commercial_work.admin();
 if p_id is null or p_stage is distinct from 'wholesale' or p_amount is null or p_amount not between 1 and 100000000000 or p_quantity is null or p_quantity not between 1 and 1000000 or p_exclusive is null or p_until is null or p_until<=now() or p_until>now()+interval '30 days' or length(btrim(coalesce(p_scope,''))) not between 1 and 2000 then raise exception 'Invalid print commitment';end if;
 select * into strict i from supply_work.items where id=p_item for update;
 select * into strict v from commercial_work.print_quote where item_id=p_item and revision=p_revision;
 select * into strict b from commercial_work.budget where id=p_budget for share;
 if not commercial_work.current_offer(p_item,p_revision) or i.owner_id=actor_id or b.revoked_at is not null or b.valid_until<p_until or v.valid_until<p_until or b.ceiling<p_amount or p_quantity>v.quantity or p_amount is distinct from v.unit_cost::bigint*p_quantity then raise exception 'Exact current quote and budget required';end if;
 if exists(select 1 from commercial_work.request q where q.item_id=p_item and q.stage=p_stage and commercial_work.cancellation_state(q.id) is distinct from 'cancelled') then raise exception 'Existing commitment requires reviewed cancellation or amendment';end if;
 insert into commercial_work.request(id,item_id,revision,stage,budget_id,amount,quantity,exclusive,scope,requested_by,expires_at) values(p_id,p_item,p_revision,p_stage,p_budget,p_amount,p_quantity,p_exclusive,btrim(p_scope),actor_id,p_until);return p_id;end $$;
create or replace function public.commercial_review(p_id uuid,p_kind text,p_evidence text) returns void language plpgsql security definer set search_path='' as $$
declare reviewer_id uuid; q commercial_work.request; b commercial_work.budget; reserved numeric;begin
 reviewer_id:=commercial_work.admin();
 if p_kind is null or p_kind not in ('rights','finance','routine') or not commercial_work.allowed(reviewer_id,p_kind) or length(btrim(coalesce(p_evidence,''))) not between 1 and 300 then raise insufficient_privilege;end if;
 select * into strict q from commercial_work.request where id=p_id for update;perform 1 from supply_work.items where id=q.item_id for update;select * into strict b from commercial_work.budget where id=q.budget_id for update;
 if commercial_work.cancellation_state(p_id) is not null or q.requested_by=reviewer_id or q.expires_at<=now() or b.revoked_at is not null or b.valid_until<=now() or not commercial_work.current_offer(q.item_id,q.revision) then raise exception 'Current independent review required';end if;
 if p_kind='owner' and exists(select 1 from commercial_work.review v where v.request_id=p_id and v.kind in ('rights','finance') and v.actor=reviewer_id) then raise exception 'Owner approval must be separate from supporting reviews';end if;
 if p_kind in ('rights','finance') and exists(select 1 from commercial_work.review v where v.request_id=p_id and v.kind='owner' and v.actor=reviewer_id) then raise exception 'Owner approval must be separate from supporting reviews';end if;
 if p_kind in ('owner','routine') then
 if exists(select 1 from commercial_work.request r where r.item_id=q.item_id and r.stage=q.stage and r.id<>q.id and commercial_work.reserved(r.id)) then raise exception 'Prior commitment requires reviewed amendment';end if;
 if p_kind is distinct from commercial_work.final_kind(p_id) or (select count(*) from commercial_work.review v where v.request_id=p_id and v.kind in ('rights','finance') and commercial_work.allowed(v.actor,v.kind))<>2 then raise exception 'Independent rights and finance reviews required';end if;
 select coalesce(sum(r.amount),0) into reserved from commercial_work.request r where r.budget_id=b.id and commercial_work.reserved(r.id);
 if reserved+q.amount>b.ceiling then raise exception 'Budget exhausted';end if;
 if q.stage in ('sample','bulk') and q.amount+(select coalesce(sum(r.amount),0) from commercial_work.request r where r.item_id=q.item_id and r.revision=q.revision and r.id<>q.id and commercial_work.reserved(r.id))>(select (v.fields->>'price_centavos')::bigint from supply_work.revisions v where v.item_id=q.item_id and v.revision=q.revision) then raise exception 'Bid total exceeded';end if;
 end if;
 insert into commercial_work.review(request_id,kind,actor,evidence) values(p_id,p_kind,reviewer_id,btrim(p_evidence));
end $$;
create or replace function owner_finance.packet(p_id uuid) returns jsonb language sql stable security invoker set search_path='' set timezone='UTC' as $$
select jsonb_build_object('id',q.id,'item_id',q.item_id,'revision',q.revision,'title',v.title,'offer_digest',owner_finance.digest(jsonb_build_object('title_fields',v.fields,'print_quote',(select to_jsonb(pq) from commercial_work.print_quote pq where pq.item_id=q.item_id and pq.revision=q.revision))),'stage',q.stage,'budget_id',b.id,'budget_label',b.label,'budget_ceiling',b.ceiling,'amount',q.amount,'quantity',q.quantity,'exclusive',q.exclusive,'scope',q.scope,'expires_at',q.expires_at,'requester',owner_finance.email_digest(u.email),'reviews',(select jsonb_agg(jsonb_build_object('kind',x.kind,'reviewer',owner_finance.email_digest(au.email),'evidence',x.evidence,'recorded_at',x.recorded_at) order by x.kind) from commercial_work.review x join auth.users au on au.id=x.actor where x.request_id=q.id and x.kind in ('rights','finance')))
from commercial_work.request q join commercial_work.budget b on b.id=q.budget_id join supply_work.revisions v on v.item_id=q.item_id and v.revision=q.revision join auth.users u on u.id=q.requested_by join public.staff_roles s on s.user_id=q.requested_by and s.role='dept_admin'
where q.id=p_id and commercial_work.cancellation_state(p_id) is null and u.email_confirmed_at is not null and u.email is not null and q.expires_at>now() and b.revoked_at is null and b.valid_until>=q.expires_at and commercial_work.final_kind(q.id)='owner' and commercial_work.current_offer(q.item_id,q.revision)
and (select count(*) from commercial_work.review x join auth.users au on au.id=x.actor where x.request_id=q.id and x.kind in ('rights','finance') and x.actor<>q.requested_by and au.email is not null and commercial_work.allowed(x.actor,x.kind))=2
$$;
create or replace function commercial_work.current_reviews(p_id uuid) returns boolean language sql stable security invoker set search_path='' set timezone='UTC' as $$
select case when commercial_work.cancellation_state(p_id) is not null then false when commercial_work.final_kind(p_id)='owner' then
 exists(select 1 from owner_finance.decision d join commercial_work.review r on r.request_id=d.request_id and r.kind='owner' and r.actor=d.owner_id where d.request_id=p_id and d.approved and d.valid_until>now() and d.submission_digest=owner_finance.digest(owner_finance.packet(p_id)))
 else coalesce((select count(*)=3 and bool_and(commercial_work.allowed(v.actor,v.kind)) from commercial_work.review v where v.request_id=p_id and v.kind in ('rights','finance','routine')),false) end
$$;
create or replace function owner_finance.apply_command(p jsonb) returns jsonb language plpgsql security invoker set search_path='' set timezone='UTC' as $$
declare k uuid; kind_name text; fp text; prior owner_finance.receipt; result_name text:='rejected'; q commercial_work.request; b commercial_work.budget; sub owner_finance.submission; body jsonb; until_at timestamptz; deadline timestamptz; owner_id uuid; owner_ref text; decision_ref text; own_hash text; approved_flag boolean; reserved numeric; group_ref text; budget_label text; amount_value bigint; target_id uuid;
begin
 k:=(p->>'id')::uuid;kind_name:=p->>'kind';deadline:=(p->>'apply_by')::timestamptz;owner_id:=(p->>'owner_id')::uuid;owner_ref:=p->>'owner_ref';decision_ref:=p->>'decision_ref';until_at:=(p->>'valid_until')::timestamptz;
 if k is null or kind_name is null or kind_name not in ('budget','decision') or owner_id is null or deadline is null or until_at is null or length(btrim(coalesce(owner_ref,''))) not between 1 and 200 or length(btrim(coalesce(decision_ref,''))) not between 1 and 200 then raise exception 'Invalid financial command';end if;
 if kind_name='budget' then
 if not(p ?& array['id','kind','apply_by','owner_id','owner_ref','decision_ref','valid_until','related_ref','label','ceiling']) or p-array['id','kind','apply_by','owner_id','owner_ref','decision_ref','valid_until','related_ref','label','ceiling']<>'{}'::jsonb then raise exception 'Invalid budget command';end if;
 else
 if not(p ?& array['id','kind','apply_by','owner_id','owner_ref','decision_ref','valid_until','request_id','submission_digest','owner_email_digest','approved']) or p-array['id','kind','apply_by','owner_id','owner_ref','decision_ref','valid_until','request_id','submission_digest','owner_email_digest','approved']<>'{}'::jsonb or jsonb_typeof(p->'approved') is distinct from 'boolean' then raise exception 'Invalid decision command';end if;end if;
 fp:=owner_finance.digest(p);perform pg_advisory_xact_lock(395226,31);
 select * into prior from owner_finance.receipt where id=k;
 if found then if prior.command_digest<>fp then raise exception 'Conflicting command';end if;return jsonb_build_object('id',k,'digest',fp,'result',prior.result,'recorded_at',prior.recorded_at);end if;
 if deadline>now() and deadline<=now()+interval '10 minutes' and until_at>now() then
 if kind_name='budget' then
 group_ref:=btrim(p->>'related_ref');budget_label:=btrim(p->>'label');amount_value:=(p->>'ceiling')::bigint;
 if length(group_ref) between 1 and 200 and length(budget_label) between 1 and 160 and amount_value between 1 and 100000000000 and until_at<=now()+interval '90 days' then
 insert into commercial_work.budget(id,related_ref,label,ceiling,owner_evidence,valid_until) values(k,group_ref,budget_label,amount_value,'HQ:'||k::text||':'||decision_ref,until_at) on conflict do nothing;
 if found then result_name:='applied';end if;end if;
 else
 target_id:=(p->>'request_id')::uuid;own_hash:=p->>'owner_email_digest';approved_flag:=(p->>'approved')::boolean;
 select * into q from commercial_work.request where id=target_id for update;
 if found then
 perform 1 from supply_work.items where id=q.item_id for update;
 select * into strict b from commercial_work.budget where id=q.budget_id for update;
 select * into sub from owner_finance.submission where request_id=q.id;
 body:=owner_finance.packet(q.id);
 if sub.request_id is not null and body is not null and sub.digest=owner_finance.digest(body) and sub.digest=p->>'submission_digest' and own_hash ~ '^[a-f0-9]{64}$' and own_hash<>body->>'requester' and not exists(select 1 from jsonb_array_elements(body->'reviews') j where j->>'reviewer'=own_hash) and until_at<=q.expires_at and until_at<=now()+interval '24 hours' and not exists(select 1 from owner_finance.decision where request_id=q.id) and not exists(select 1 from commercial_work.review where request_id=q.id and kind in ('owner','routine')) then
 select coalesce(sum(r.amount),0) into reserved from commercial_work.request r where r.budget_id=b.id and commercial_work.reserved(r.id);
 if not approved_flag or (reserved+q.amount<=b.ceiling and not exists(select 1 from commercial_work.request r where r.item_id=q.item_id and r.stage=q.stage and r.id<>q.id and commercial_work.reserved(r.id)) and (q.stage not in ('sample','bulk') or q.amount+(select coalesce(sum(r.amount),0) from commercial_work.request r where r.item_id=q.item_id and r.revision=q.revision and r.id<>q.id and commercial_work.reserved(r.id))<=(select (v.fields->>'price_centavos')::bigint from supply_work.revisions v where v.item_id=q.item_id and v.revision=q.revision))) then
 insert into owner_finance.decision(request_id,command_id,submission_digest,owner_id,owner_ref,decision_ref,approved,valid_until) values(q.id,k,sub.digest,owner_id,owner_ref,decision_ref,approved_flag,until_at);
 if approved_flag then insert into commercial_work.review(request_id,kind,actor,evidence) values(q.id,'owner',owner_id,'HQ:'||k::text||':'||decision_ref);end if;
 result_name:='applied';end if;end if;end if;
 end if;end if;
 insert into owner_finance.receipt(id,command_digest,kind,result) values(k,fp,kind_name,result_name) returning * into prior;
 return jsonb_build_object('id',k,'digest',fp,'result',prior.result,'recorded_at',prior.recorded_at);
end $$;
create or replace function public.commercial_workspace() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=auth.uid(); staff boolean;begin
 staff:=exists(select 1 from public.staff_roles s join auth.users u on u.id=s.user_id where s.user_id=actor and s.role='dept_admin' and u.email_confirmed_at is not null);
 if not staff and not exists(select 1 from auth.users u where u.id=actor and u.email_confirmed_at is not null and supply_work.active_role(actor) in ('creator','publisher')) then raise insufficient_privilege;end if;
 return jsonb_build_object('staff',staff,'scopes',case when staff then (select coalesce(jsonb_agg(scope),'[]'::jsonb) from commercial_work.delegation where user_id=actor and commercial_work.allowed(actor,scope)) else '[]'::jsonb end,
 'budgets',case when staff then (select coalesce(jsonb_agg(jsonb_build_object('id',b.id,'label',b.label,'ceiling',b.ceiling,'reserved',(select coalesce(sum(r.amount),0) from commercial_work.request r where r.budget_id=b.id and commercial_work.reserved(r.id)))), '[]'::jsonb) from commercial_work.budget b where b.revoked_at is null and b.valid_until>now()) else '[]'::jsonb end,
 'offers',case when staff then (select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'revision',i.head,'title',v.title,'role',i.supplier_role,'fields',(select to_jsonb(pq) from commercial_work.print_quote pq where pq.item_id=i.id and pq.revision=i.head))), '[]'::jsonb) from supply_work.items i join supply_work.revisions v on v.item_id=i.id and v.revision=i.head where commercial_work.current_offer(i.id,i.head)) else '[]'::jsonb end,
 'cases',(select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'title',v.title,'print_ref',(select pq.edition_ref from commercial_work.print_quote pq where pq.item_id=r.item_id and pq.revision=r.revision),'stage',r.stage,'amount',r.amount,'quantity',r.quantity,'scope',r.scope,'revision',r.revision,'contract_ref',c.contract_ref,'notice_ref',c.notice_ref,'expires_at',r.expires_at,'final_kind',case when staff then commercial_work.final_kind(r.id) end,'mine',r.requested_by=actor,'current_authorization',case when staff then r.expires_at>now() and commercial_work.current_offer(r.item_id,r.revision) and commercial_work.current_reviews(r.id) and exists(select 1 from commercial_work.budget b where b.id=r.budget_id and b.revoked_at is null and b.valid_until>now()) else false end,'my_reviews',case when staff then (select coalesce(jsonb_agg(kind),'[]'::jsonb) from commercial_work.review where request_id=r.id and commercial_work.review.actor=auth.uid()) else '[]'::jsonb end,'reviews',case when staff then (select coalesce(jsonb_agg(kind),'[]'::jsonb) from commercial_work.review where request_id=r.id) else '[]'::jsonb end,'deliveries',(select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'subject',d.subject_ref,'quantity',d.quantity,'reference',d.delivery_ref,'accepted_units',a.accepted_units,'acceptance_ref',a.acceptance_ref,'payable',a.payable,'paid',p.amount,'confirmed_at',p.confirmed_at,'execution_recorded',e.delivery_id is not null,'executed_by_me',case when staff then e.executed_by=auth.uid() else false end,'accepted_by_me',case when staff then a.actor=auth.uid() else false end) order by d.submitted_at),'[]'::jsonb) from commercial_work.delivery d left join commercial_work.acceptance a on a.delivery_id=d.id left join commercial_work.payment p on p.delivery_id=d.id left join commercial_work.payment_execution e on e.delivery_id=d.id where d.request_id=r.id)) order by r.requested_at desc),'[]'::jsonb) from commercial_work.request r join supply_work.items i on i.id=r.item_id join supply_work.revisions v on v.item_id=r.item_id and v.revision=r.revision left join commercial_work.contract c on c.request_id=r.id where staff or (i.owner_id=actor and c.request_id is not null)));
end $$;
revoke all on all functions in schema commercial_work from public,anon,authenticated,service_role;
revoke all on all functions in schema owner_finance from public,anon,authenticated,service_role;
revoke all on function public.commercial_request_cancel(uuid,uuid,text,text),public.commercial_review_cancel(uuid,text,text),public.commercial_cancellation_status() from public,anon,authenticated,service_role;
grant execute on function public.commercial_request_cancel(uuid,uuid,text,text),public.commercial_review_cancel(uuid,text,text),public.commercial_cancellation_status() to authenticated;

create or replace function public.commercial_submit_delivery(p_id uuid,p_contract uuid,p_subject text,p_quantity integer,p_reference text) returns void language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); q commercial_work.request;begin
 select r.* into strict q from commercial_work.request r join commercial_work.contract c on c.request_id=r.id where r.id=p_contract for update of r;
 if not exists(select 1 from supply_work.items i join auth.users u on u.id=i.owner_id where i.id=q.item_id and i.owner_id=actor and u.email_confirmed_at is not null and supply_work.active_role(actor)=i.supplier_role) then raise insufficient_privilege;end if;
 if p_subject is distinct from (select edition_ref from commercial_work.print_quote where item_id=q.item_id and revision=q.revision) then raise exception 'Exact contracted print edition required';end if;
 if p_quantity is null or p_quantity<1 or p_quantity+(select coalesce(sum(d.quantity),0) from commercial_work.delivery d where d.request_id=q.id)>q.quantity then raise exception 'Delivery exceeds contract scope';end if;
 insert into commercial_work.delivery(id,request_id,subject_ref,quantity,delivery_ref,submitted_by) values(p_id,q.id,btrim(p_subject),p_quantity,btrim(p_reference),actor);
end $$;
create or replace function public.commercial_accept(p_delivery uuid,p_units integer,p_payable bigint,p_acceptance text,p_invoice text) returns void language plpgsql security definer set search_path='' as $$
declare actor uuid; d commercial_work.delivery; q commercial_work.request;begin
 actor:=commercial_work.admin();if not commercial_work.allowed(actor,'acceptance') then raise insufficient_privilege;end if;
 select * into strict d from commercial_work.delivery where id=p_delivery;select * into strict q from commercial_work.request where id=d.request_id for update;
 if p_payable is distinct from (select unit_cost::bigint*p_units from commercial_work.print_quote where item_id=q.item_id and revision=q.revision) then raise exception 'Payable must match accepted copies at agreed unit cost';end if;
 if actor=q.requested_by or actor=d.submitted_by or p_units is null or p_units not between 0 and d.quantity or p_payable is null or p_payable<0 or (p_units=0 and p_payable<>0) or p_payable+(select coalesce(sum(a.payable),0) from commercial_work.acceptance a join commercial_work.delivery x on x.id=a.delivery_id where x.request_id=q.id)>q.amount then raise exception 'Independent acceptance and contract cap required';end if;
 insert into commercial_work.acceptance(delivery_id,accepted_units,payable,acceptance_ref,invoice_ref,actor) values(p_delivery,p_units,p_payable,btrim(p_acceptance),btrim(p_invoice),actor);
end $$;

create function public.print_submit_quote(p_item uuid,p_revision integer,p_ref text,p_volume integer,p_cost integer,p_qty integer,p_until timestamptz,p_terms text) returns void language plpgsql security definer set search_path='' as $$
declare actor_id uuid:=auth.uid();i supply_work.items;begin
 select * into strict i from supply_work.items where id=p_item for update;
 if actor_id is null or i.owner_id<>actor_id or not commercial_work.qualified_title(p_item,p_revision) or not exists(select 1 from auth.users u where u.id=actor_id and u.email_confirmed_at is not null) then raise insufficient_privilege;end if;
 if p_until is null or p_until<=now() or p_until>now()+interval '90 days' or p_cost is null or p_qty is null or p_volume is null or length(btrim(coalesce(p_ref,''))) not between 1 and 160 or length(btrim(coalesce(p_terms,''))) not between 1 and 300 then raise exception 'Invalid print quote';end if;
 insert into commercial_work.print_quote(item_id,revision,edition_ref,volume_number,unit_cost,quantity,valid_until,terms_ref,submitted_by) values(p_item,p_revision,btrim(p_ref),p_volume,p_cost,p_qty,p_until,btrim(p_terms),actor_id);
end $$;
create function public.print_quote_workspace() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor_id uuid:=auth.uid();begin
 if actor_id is null or not exists(select 1 from auth.users u where u.id=actor_id and u.email_confirmed_at is not null and supply_work.active_role(actor_id) in ('creator','publisher')) then raise insufficient_privilege;end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'revision',i.head,'title',v.title,'quote',to_jsonb(q)) order by i.updated_at desc),'[]'::jsonb) from supply_work.items i join supply_work.revisions v on v.item_id=i.id and v.revision=i.head left join commercial_work.print_quote q on q.item_id=i.id and q.revision=i.head where i.owner_id=actor_id and commercial_work.qualified_title(i.id,i.head));
end $$;
create table commercial_work.print_release(
 request_id uuid primary key references commercial_work.contract,work_id text not null check(length(work_id) between 1 and 160),new_work boolean not null,
 item_net integer not null check(item_net>0),unit_tax integer not null check(unit_tax>=0),shipping integer not null check(shipping>=0),
 rights_ref text not null check(length(btrim(rights_ref)) between 1 and 300),terms_ref text not null check(length(btrim(terms_ref)) between 1 and 300),location text not null check(length(btrim(location)) between 1 and 120),
 sale_from timestamptz not null,sale_until timestamptz not null,prepared_by uuid not null,prepared_at timestamptz not null default statement_timestamp(),check(sale_until>sale_from)
);
create table commercial_work.print_receipt(
 delivery_id uuid primary key references commercial_work.acceptance,edition_id uuid not null references book_sales.editions,lot_id uuid not null unique,
 reviewer_id uuid not null,review_ref text not null check(length(btrim(review_ref)) between 1 and 300),recorded_at timestamptz not null default statement_timestamp()
);
alter table commercial_work.print_release enable row level security;alter table commercial_work.print_receipt enable row level security;
revoke all on commercial_work.print_release,commercial_work.print_receipt from public,anon,authenticated,service_role;
create function public.print_prepare_release(p_request uuid,p_work text,p_new boolean,p_net integer,p_tax integer,p_shipping integer,p_rights text,p_terms text,p_location text,p_from timestamptz,p_until timestamptz) returns void language plpgsql security definer set search_path='' as $$
declare actor_id uuid;q commercial_work.request;w text;v supply_work.revisions;begin
 actor_id:=commercial_work.admin();
 select r.* into strict q from commercial_work.request r join commercial_work.contract c on c.request_id=r.id where r.id=p_request for update of r;
 if q.requested_by<>actor_id then raise insufficient_privilege;end if;
 select * into strict v from supply_work.revisions where item_id=q.item_id and revision=q.revision;
 if p_new is null or p_from is null or p_until is null or p_until<=greatest(now(),p_from) or p_until>now()+interval '366 days' or p_net is null or p_tax is null or p_shipping is null then raise exception 'Invalid retail terms';end if;
 w:=case when p_new then 'print/'||q.item_id::text else btrim(p_work) end;
 if not p_new and not exists(select 1 from manga_analytics.dim_work d where d.work_id=w and d.content_kind=v.fields->>'content_kind') then raise exception 'Verified matching title required';end if;
 insert into commercial_work.print_release(request_id,work_id,new_work,item_net,unit_tax,shipping,rights_ref,terms_ref,location,sale_from,sale_until,prepared_by) values(q.id,w,p_new,p_net,p_tax,p_shipping,btrim(p_rights),btrim(p_terms),btrim(p_location),p_from,p_until,actor_id);
end $$;
create function public.print_publish_receipt(p_delivery uuid,p_ref text) returns uuid language plpgsql security definer set search_path='' as $$
declare actor_id uuid;d commercial_work.delivery;a commercial_work.acceptance;q commercial_work.request;pr commercial_work.print_release;pq commercial_work.print_quote;i supply_work.items;v supply_work.revisions;vol uuid;ed uuid;lot uuid:=gen_random_uuid();existing book_sales.editions;
begin
 actor_id:=commercial_work.admin();if not commercial_work.allowed(actor_id,'rights') or not commercial_work.allowed(actor_id,'finance') or not commercial_work.allowed(actor_id,'acceptance') then raise insufficient_privilege;end if;
 select * into strict a from commercial_work.acceptance where delivery_id=p_delivery for update;
 select * into strict d from commercial_work.delivery where id=p_delivery;
 select * into strict q from commercial_work.request where id=d.request_id for update;
 select * into strict pr from commercial_work.print_release where request_id=q.id;
 select * into strict pq from commercial_work.print_quote where item_id=q.item_id and revision=q.revision;
 select * into strict i from supply_work.items where id=q.item_id;
 select * into strict v from supply_work.revisions where item_id=q.item_id and revision=q.revision;
 if actor_id in (q.requested_by,pr.prepared_by,d.submitted_by) or a.accepted_units<=0 or a.payable<>pq.unit_cost::bigint*a.accepted_units or pr.sale_until<=now() or length(btrim(coalesce(p_ref,''))) not between 1 and 300 then raise exception 'Independent current print release required';end if;
 if exists(select 1 from commercial_work.print_receipt where delivery_id=p_delivery) then raise exception 'Receipt already published';end if;
 perform pg_advisory_xact_lock(hashtextextended(pr.work_id||'/'||pq.volume_number,76121));
 if pr.new_work then
 if exists(select 1 from manga_analytics.dim_work w where lower(w.title)=lower(v.title) and w.content_kind=v.fields->>'content_kind' and w.work_id<>pr.work_id) then raise exception 'Existing title mapping requires review';end if;
 insert into manga_analytics.dim_work(work_id,title,content_kind) values(pr.work_id,v.title,v.fields->>'content_kind') on conflict(work_id) do nothing;
 end if;
 if not exists(select 1 from manga_analytics.dim_work where work_id=pr.work_id and content_kind=v.fields->>'content_kind') then raise exception 'Title mapping unavailable';end if;
 insert into book_sales.volumes(volume_id,work_id,volume_number,title) values(gen_random_uuid(),pr.work_id,pq.volume_number,left(v.title,180)) on conflict(work_id,volume_number) do nothing;
 select volume_id into strict vol from book_sales.volumes where work_id=pr.work_id and volume_number=pq.volume_number;
 select * into existing from book_sales.editions where volume_id=vol and format='print';
 if found then
 if (existing.supplier_key,existing.item_net,existing.unit_tax,existing.shipping,existing.terms_ref,existing.rights_ref,existing.holder_bps,existing.sale_from,existing.sale_until) is distinct from (i.owner_id::text,pr.item_net,pr.unit_tax,pr.shipping,pr.terms_ref,pr.rights_ref,0,pr.sale_from,pr.sale_until) or existing.paused_at is not null then raise exception 'Existing print offer needs reviewed amendment';end if;
 ed:=existing.edition_id;
 else ed:=gen_random_uuid();insert into book_sales.editions(edition_id,volume_id,format,offer_revision,supplier_key,item_net,unit_tax,shipping,terms_ref,rights_ref,holder_bps,sale_from,sale_until,continued_access) values(ed,vol,'print',1,i.owner_id::text,pr.item_net,pr.unit_tax,pr.shipping,pr.terms_ref,pr.rights_ref,0,pr.sale_from,pr.sale_until,false);end if;
 insert into commercial_work.print_receipt(delivery_id,edition_id,lot_id,reviewer_id,review_ref) values(p_delivery,ed,lot,actor_id,btrim(p_ref));
 insert into book_sales.stock_lots(lot_id,edition_id,location,received_at,accepted_units,cost_centavos,acceptance_ref) values(lot,ed,pr.location,a.recorded_at,a.accepted_units,pq.unit_cost,a.acceptance_ref);
 return ed;
end $$;
-- Allow independently inspected customer returns with original lot cost, and exact accepted supplier receipts only.
create function commercial_work.print_lot_gate() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if exists(select 1 from commercial_work.print_receipt x join commercial_work.acceptance a on a.delivery_id=x.delivery_id join commercial_work.delivery d on d.id=x.delivery_id join commercial_work.request q on q.id=d.request_id join commercial_work.print_quote pq on pq.item_id=q.item_id and pq.revision=q.revision join commercial_work.print_release pr on pr.request_id=q.id where x.lot_id=new.lot_id and x.edition_id=new.edition_id and pr.location=new.location and a.recorded_at=new.received_at and a.accepted_units=new.accepted_units and pq.unit_cost=new.cost_centavos and a.acceptance_ref=new.acceptance_ref)
 or exists(select 1 from book_sales.returns rt join book_sales.deliveries d on d.event_id=rt.delivery_id join book_sales.shipments s on s.shipment_id=d.shipment_id join book_sales.stock_lots l on l.lot_id=s.lot_id where rt.return_id=new.lot_id and l.edition_id=new.edition_id and l.location=new.location and rt.received_at=new.received_at and rt.sellable_units=new.accepted_units and l.cost_centavos is not distinct from new.cost_centavos and new.acceptance_ref='return/'||rt.return_id) then return new;end if;
 raise exception 'Accepted print receipt or inspected return required';
end $$;
create trigger commercial_print_lot_gate before insert on book_sales.stock_lots for each row execute function commercial_work.print_lot_gate();
create function public.print_release_workspace() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor_id uuid;begin actor_id:=commercial_work.admin();
return jsonb_build_object('works',(select coalesce(jsonb_agg(jsonb_build_object('id',work_id,'title',title,'kind',content_kind) order by title),'[]'::jsonb) from manga_analytics.dim_work),
'can_publish',commercial_work.allowed(actor_id,'rights') and commercial_work.allowed(actor_id,'finance') and commercial_work.allowed(actor_id,'acceptance'),
'contracts',(select coalesce(jsonb_agg(jsonb_build_object('id',q.id,'title',v.title,'kind',v.fields->>'content_kind','edition_ref',pq.edition_ref,'volume',pq.volume_number,'cost',pq.unit_cost,'mine',q.requested_by=actor_id,'release',to_jsonb(pr),'deliveries',(select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'units',a.accepted_units,'reference',a.acceptance_ref,'published',x.edition_id) order by d.submitted_at),'[]'::jsonb) from commercial_work.delivery d join commercial_work.acceptance a on a.delivery_id=d.id left join commercial_work.print_receipt x on x.delivery_id=d.id where d.request_id=q.id and a.accepted_units>0)) order by q.requested_at desc),'[]'::jsonb) from commercial_work.request q join commercial_work.contract c on c.request_id=q.id join commercial_work.print_quote pq on pq.item_id=q.item_id and pq.revision=q.revision join supply_work.revisions v on v.item_id=q.item_id and v.revision=q.revision left join commercial_work.print_release pr on pr.request_id=q.id));
end $$;
revoke all on all functions in schema commercial_work from public,anon,authenticated,service_role;
revoke all on function public.print_submit_quote(uuid,integer,text,integer,integer,integer,timestamptz,text),public.print_quote_workspace(),public.print_prepare_release(uuid,text,boolean,integer,integer,integer,text,text,text,timestamptz,timestamptz),public.print_publish_receipt(uuid,text),public.print_release_workspace() from public,anon,authenticated,service_role;
grant execute on function public.print_submit_quote(uuid,integer,text,integer,integer,integer,timestamptz,text),public.print_quote_workspace(),public.print_prepare_release(uuid,text,boolean,integer,integer,integer,text,text,text,timestamptz,timestamptz),public.print_publish_receipt(uuid,text),public.print_release_workspace() to authenticated;
