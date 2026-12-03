-- Digital rights-holder payouts: cumulative released statements less actual confirmed payments.
-- Independent named scopes; no bank details, money movement, or automatic authority.
create table book_settlement.payout_delegation(user_id uuid not null references auth.users(id),scope text not null check(scope in ('prepare','authorize','verify')),authority_ref text not null check(length(btrim(authority_ref)) between 1 and 200),valid_from timestamptz not null,valid_until timestamptz not null,revoked_at timestamptz,primary key(user_id,scope),check(valid_until>valid_from));
create table book_settlement.payout_request(id uuid primary key,supplier_id uuid not null references auth.users(id),through_month date not null check(extract(day from through_month)=1),snapshot jsonb not null,digest text not null check(digest ~ '^[a-f0-9]{64}$'),amount bigint not null check(amount>0),payee_review_ref text not null check(length(btrim(payee_review_ref)) between 1 and 300),prepared_by uuid not null,prepared_at timestamptz not null default statement_timestamp(),expires_at timestamptz not null,check(expires_at>prepared_at));
create table book_settlement.payout_authorization(request_id uuid primary key references book_settlement.payout_request,actor uuid not null,authority_ref text not null check(length(btrim(authority_ref)) between 1 and 300),authorized_at timestamptz not null default statement_timestamp());
create table book_settlement.payout_resolution(request_id uuid primary key references book_settlement.payout_request,actor uuid not null,outcome text not null check(outcome in ('confirmed','cancelled')),provider_ref text unique,evidence_ref text not null check(length(btrim(evidence_ref)) between 1 and 300),amount bigint not null,confirmed_at timestamptz,recorded_at timestamptz not null default statement_timestamp(),check((outcome='confirmed' and amount>0 and provider_ref is not null and length(btrim(provider_ref)) between 1 and 300 and confirmed_at is not null) or (outcome='cancelled' and amount=0 and provider_ref is null and confirmed_at is null)));
alter table book_settlement.payout_delegation enable row level security;
alter table book_settlement.payout_request enable row level security;
alter table book_settlement.payout_authorization enable row level security;
alter table book_settlement.payout_resolution enable row level security;
revoke all on book_settlement.payout_delegation,book_settlement.payout_request,book_settlement.payout_authorization,book_settlement.payout_resolution from public,anon,authenticated,service_role;
create function book_settlement.payout_allowed(p_actor uuid,p_scope text) returns boolean language sql stable security invoker set search_path='' as $$
select exists(select 1 from book_settlement.payout_delegation d join public.staff_roles s on s.user_id=d.user_id and s.role='dept_admin' join auth.users u on u.id=d.user_id where d.user_id=p_actor and d.scope=p_scope and u.email_confirmed_at is not null and d.revoked_at is null and d.valid_from<=now() and d.valid_until>now())
$$;
create function book_settlement.payout_snapshot(p_supplier uuid,p_month date) returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare m date;s book_settlement.statement;body jsonb;periods jsonb:='[]'::jsonb;earned numeric:=0;paid numeric;share numeric;
begin
 if p_supplier is null or p_month is distinct from (date_trunc('month',now() at time zone 'Asia/Manila')-interval '1 month')::date then return null;end if;
 -- Do not treat missing, expired, unreleased, or changed months as zero.
 for m in select distinct x.month from (select v.month from book_sales.digital_supplier_statement v where v.supplier_key=p_supplier::text union select st.month from book_settlement.statement st where st.supplier_id=p_supplier) x where x.month<=p_month order by x.month loop
 select * into s from book_settlement.statement st where st.supplier_id=p_supplier and st.month=m order by revision desc limit 1;
 body:=book_settlement.candidate(p_supplier,m);
 if s.revision is null or body is null or s.digest is distinct from encode(sha256(convert_to(body::text,'UTF8')),'hex') or not exists(select 1 from book_settlement.release v where v.supplier_id=p_supplier and v.month=m and v.revision=s.revision) then return null;end if;
 select coalesce(sum((x->>'rights_holder_centavos')::numeric),0) into share from jsonb_array_elements(s.body->'rows') x;
 earned:=earned+share;periods:=periods||jsonb_build_array(jsonb_build_object('month',m,'revision',s.revision,'digest',s.digest,'share',share));
 end loop;
 if jsonb_array_length(periods)=0 then return null;end if;
 select coalesce(sum(z.amount),0) into paid from book_settlement.payout_request q join book_settlement.payout_resolution z on z.request_id=q.id where q.supplier_id=p_supplier and z.outcome='confirmed';
 if abs(earned)>1000000000000000 or paid>1000000000000000 then raise exception 'Balance requires reconciliation';end if;
 return jsonb_build_object('supplier',p_supplier,'through_month',p_month,'periods',periods,'earned',earned,'paid',paid,'balance',earned-paid);
end $$;
create function public.manga_payout_workspace() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=auth.uid();m date:=(date_trunc('month',now() at time zone 'Asia/Manila')-interval '1 month')::date;
begin
 if not (book_settlement.payout_allowed(actor,'prepare') or book_settlement.payout_allowed(actor,'authorize') or book_settlement.payout_allowed(actor,'verify')) then raise insufficient_privilege;end if;
 return jsonb_build_object('month',m,'scopes',(select coalesce(jsonb_agg(scope),'[]'::jsonb) from book_settlement.payout_delegation where user_id=actor and book_settlement.payout_allowed(actor,scope)),
 'suppliers',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'name',a.display_name,'snapshot',c.body,'digest',encode(sha256(convert_to(c.body::text,'UTF8')),'hex'),'pending',exists(select 1 from book_settlement.payout_request q where q.supplier_id=x.id and not exists(select 1 from book_settlement.payout_resolution z where z.request_id=q.id))) order by a.display_name,x.id),'[]'::jsonb) from (select distinct supplier_id as id from book_settlement.statement) x left join public.portal_accounts a on a.user_id=x.id cross join lateral (select book_settlement.payout_snapshot(x.id,m) as body) c),
 'requests',(select coalesce(jsonb_agg(jsonb_build_object('id',q.id,'supplier',a.display_name,'month',q.through_month,'amount',q.amount,'expires_at',q.expires_at,'payee_ref',q.payee_review_ref,'prepared_by_me',q.prepared_by=actor,'authorized_by_me',v.actor=actor,'authorized_at',v.authorized_at,'current',q.expires_at>now() and q.digest=encode(sha256(convert_to(book_settlement.payout_snapshot(q.supplier_id,q.through_month)::text,'UTF8')),'hex'),'outcome',z.outcome,'confirmed_at',z.confirmed_at,'provider_ref',z.provider_ref) order by q.prepared_at desc),'[]'::jsonb) from (select * from book_settlement.payout_request order by prepared_at desc limit 100) q left join public.portal_accounts a on a.user_id=q.supplier_id left join book_settlement.payout_authorization v on v.request_id=q.id left join book_settlement.payout_resolution z on z.request_id=q.id));
end $$;
create function public.manga_prepare_payout(p_id uuid,p_supplier uuid,p_month date,p_digest text,p_payee_ref text,p_until timestamptz) returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid();body jsonb;amt bigint;
begin
 if not book_settlement.payout_allowed(actor,'prepare') then raise insufficient_privilege;end if;
 if p_id is null or p_supplier is null or actor=p_supplier or p_until is null or p_until<=now() or p_until>now()+interval '7 days' or length(btrim(coalesce(p_payee_ref,''))) not between 1 and 300 then raise exception 'Invalid payout request';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_supplier::text,41201));
 if exists(select 1 from book_settlement.payout_request q where q.supplier_id=p_supplier and not exists(select 1 from book_settlement.payout_resolution z where z.request_id=q.id)) then raise exception 'Resolve previous payout';end if;
 body:=book_settlement.payout_snapshot(p_supplier,p_month);
 if body is null or p_digest is distinct from encode(sha256(convert_to(body::text,'UTF8')),'hex') then raise exception 'Current released statements required';end if;
 amt:=(body->>'balance')::bigint;if amt<=0 then raise exception 'No positive balance';end if;
 insert into book_settlement.payout_request(id,supplier_id,through_month,snapshot,digest,amount,payee_review_ref,prepared_by,expires_at) values(p_id,p_supplier,p_month,body,p_digest,amt,btrim(p_payee_ref),actor,p_until);
 return p_id;
end $$;
create function public.manga_authorize_payout(p_id uuid,p_authority text) returns void language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid();q book_settlement.payout_request;body jsonb;begin
 if not book_settlement.payout_allowed(actor,'authorize') then raise insufficient_privilege;end if;
 select * into strict q from book_settlement.payout_request where id=p_id for update;perform pg_advisory_xact_lock(hashtextextended(q.supplier_id::text,41201));
 body:=book_settlement.payout_snapshot(q.supplier_id,q.through_month);
 if actor in (q.prepared_by,q.supplier_id) or q.expires_at<=now() or not book_settlement.payout_allowed(q.prepared_by,'prepare') or body is null or q.digest is distinct from encode(sha256(convert_to(body::text,'UTF8')),'hex') or exists(select 1 from book_settlement.payout_resolution z where z.request_id=p_id) or length(btrim(coalesce(p_authority,''))) not between 1 and 300 then raise exception 'Independent current payout review required';end if;
 insert into book_settlement.payout_authorization(request_id,actor,authority_ref) values(p_id,actor,btrim(p_authority));
end $$;
create function public.manga_resolve_payout(p_id uuid,p_outcome text,p_amount bigint,p_provider text,p_evidence text,p_confirmed_at timestamptz) returns void language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid();q book_settlement.payout_request;v book_settlement.payout_authorization;begin
 if not book_settlement.payout_allowed(actor,'verify') then raise insufficient_privilege;end if;
 select * into strict q from book_settlement.payout_request where id=p_id for update;perform pg_advisory_xact_lock(hashtextextended(q.supplier_id::text,41201));select * into v from book_settlement.payout_authorization where request_id=p_id;
 if actor in (q.prepared_by,q.supplier_id) or actor=v.actor or length(btrim(coalesce(p_evidence,''))) not between 1 and 300 or p_outcome is null or p_outcome not in ('confirmed','cancelled') then raise exception 'Independent resolution required';end if;
 if p_outcome='confirmed' then
 if v.request_id is null or p_amount is distinct from q.amount or p_confirmed_at is null or p_confirmed_at<v.authorized_at or p_confirmed_at>q.expires_at or p_confirmed_at>now() or length(btrim(coalesce(p_provider,''))) not between 1 and 300 then raise exception 'Matched authorized payment required';end if;
 insert into book_settlement.payout_resolution(request_id,actor,outcome,provider_ref,evidence_ref,amount,confirmed_at) values(p_id,actor,p_outcome,btrim(p_provider),btrim(p_evidence),p_amount,p_confirmed_at);
 else
 -- Cancellation means an independent reconciliation verified that no transfer occurred.
 if p_amount is distinct from 0::bigint or p_provider is not null or p_confirmed_at is not null then raise exception 'Invalid cancellation';end if;
 insert into book_settlement.payout_resolution(request_id,actor,outcome,evidence_ref,amount) values(p_id,actor,p_outcome,btrim(p_evidence),0);
 end if;
end $$;
create function public.manga_my_payouts() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=auth.uid();begin
 if actor is null or not exists(select 1 from auth.users u join public.portal_accounts a on a.user_id=u.id where u.id=actor and u.email_confirmed_at is not null and a.status='active' and (a.account_type in ('creator','publisher') or exists(select 1 from public.supplier_relationships s where s.user_id=actor and s.supplier_type in ('creator','publisher') and s.status='completed'))) then raise insufficient_privilege;end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('id',q.id,'through_month',q.through_month,'amount',q.amount,'confirmed_at',z.confirmed_at,'reference',z.provider_ref) order by z.confirmed_at desc),'[]'::jsonb) from book_settlement.payout_request q join book_settlement.payout_resolution z on z.request_id=q.id where q.supplier_id=actor and z.outcome='confirmed');
end $$;
create function book_settlement.revoke_staff_delegations() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if tg_op='UPDATE' and new.role is not distinct from old.role and new.created_at is not distinct from old.created_at then return new;end if;
 update book_settlement.reviewer set revoked_at=statement_timestamp() where user_id=old.user_id and revoked_at is null;
 update book_settlement.payout_delegation set revoked_at=statement_timestamp() where user_id=old.user_id and revoked_at is null;
 if tg_op='UPDATE' then return new;end if;return old;
end $$;
create trigger book_settlement_staff_revocation after delete or update on public.staff_roles for each row execute function book_settlement.revoke_staff_delegations();
revoke all on all functions in schema book_settlement from public,anon,authenticated,service_role;
revoke all on function public.manga_payout_workspace() from public,anon,authenticated,service_role;grant execute on function public.manga_payout_workspace() to authenticated;
revoke all on function public.manga_prepare_payout(uuid,uuid,date,text,text,timestamptz) from public,anon,authenticated,service_role;grant execute on function public.manga_prepare_payout(uuid,uuid,date,text,text,timestamptz) to authenticated;
revoke all on function public.manga_authorize_payout(uuid,text) from public,anon,authenticated,service_role;grant execute on function public.manga_authorize_payout(uuid,text) to authenticated;
revoke all on function public.manga_resolve_payout(uuid,text,bigint,text,text,timestamptz) from public,anon,authenticated,service_role;grant execute on function public.manga_resolve_payout(uuid,text,bigint,text,text,timestamptz) to authenticated;
revoke all on function public.manga_my_payouts() from public,anon,authenticated,service_role;grant execute on function public.manga_my_payouts() to authenticated;
