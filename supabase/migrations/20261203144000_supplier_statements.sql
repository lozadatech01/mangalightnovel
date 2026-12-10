-- Versioned supplier statements. A statement is not a payment instruction or evidence of disbursement.
create schema book_settlement;
revoke all on schema book_settlement from public,anon,authenticated,service_role;
create table book_settlement.reviewer(
 user_id uuid primary key references auth.users(id), delegation_ref text not null check(length(btrim(delegation_ref)) between 1 and 200),
 valid_from timestamptz not null,valid_until timestamptz not null,revoked_at timestamptz,check(valid_until>valid_from)
);
create table book_settlement.statement(
 supplier_id uuid not null references auth.users(id), month date not null check(extract(day from month)=1), revision integer not null check(revision>0),
 body jsonb not null,digest text not null check(digest ~ '^[a-f0-9]{64}$'), reconciliation_ref text not null check(length(btrim(reconciliation_ref)) between 1 and 300),
 prepared_by uuid not null,prepared_at timestamptz not null default statement_timestamp(),
 primary key(supplier_id,month,revision)
);
create table book_settlement.release(
 supplier_id uuid not null, month date not null, revision integer not null, reviewer uuid not null,
 review_ref text not null check(length(btrim(review_ref)) between 1 and 300),
 released_at timestamptz not null default statement_timestamp(),
 primary key(supplier_id,month,revision),foreign key(supplier_id,month,revision) references book_settlement.statement
);
alter table book_settlement.reviewer enable row level security;
alter table book_settlement.statement enable row level security;
alter table book_settlement.release enable row level security;
revoke all on all tables in schema book_settlement from public,anon,authenticated,service_role;
create function book_settlement.require_reviewer() returns uuid language plpgsql stable security invoker set search_path='' as $$
declare actor uuid:=auth.uid();begin
 if not exists(select 1 from book_settlement.reviewer d join public.staff_roles s on s.user_id=d.user_id and s.role='dept_admin' join auth.users u on u.id=d.user_id where d.user_id=actor and u.email_confirmed_at is not null and d.revoked_at is null and d.valid_from<=now() and d.valid_until>now()) then raise insufficient_privilege;end if;return actor;end $$;
create function book_settlement.candidate(p_supplier uuid,p_month date) returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare body jsonb;begin
 if p_supplier is null or p_month is null or extract(day from p_month)<>1 or p_month>=date_trunc('month',now() at time zone 'Asia/Manila')::date or p_month<(date_trunc('month',now() at time zone 'Asia/Manila')-interval '24 months')::date then return null;end if;
 if not manga_analytics.commercial_covered(p_month,(p_month+interval '1 month')::date-1) then return null;end if;
 select jsonb_agg(jsonb_build_object('terms_ref',s.terms_ref,'earned_centavos',s.earned_centavos,'credited_centavos',s.credited_centavos,'rights_holder_centavos',s.rights_holder_centavos,'loxada_centavos',s.loxada_before_provider_fees_centavos) order by s.terms_ref) into body
 from book_sales.digital_supplier_statement s where s.supplier_key=p_supplier::text and s.month=p_month;
 if body is null then return null;end if;
 return jsonb_build_object('supplier',p_supplier,'month',p_month,'rows',body);
end $$;
create function public.manga_statement_review(p_month date) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin perform book_settlement.require_reviewer();
 if p_month is null or extract(day from p_month)<>1 or p_month>=date_trunc('month',now() at time zone 'Asia/Manila')::date or p_month<(date_trunc('month',now() at time zone 'Asia/Manila')-interval '24 months')::date then raise exception 'Invalid period';end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('supplier',x.id,'name',a.display_name,'candidate',c.body,'digest',encode(sha256(convert_to(c.body::text,'UTF8')),'hex'),'latest_revision',s.revision,'latest_digest',s.digest,'latest_body',s.body,'released_at',v.released_at,'can_release',s.prepared_by<>auth.uid() and c.body is not null and s.digest=encode(sha256(convert_to(c.body::text,'UTF8')),'hex') and v.released_at is null) order by a.display_name,x.id),'[]'::jsonb)
 from (select u.id from auth.users u where exists(select 1 from book_sales.digital_supplier_statement l where l.supplier_key=u.id::text and l.month=p_month) or exists(select 1 from book_settlement.statement st where st.supplier_id=u.id and st.month=p_month)) x
 left join public.portal_accounts a on a.user_id=x.id
 cross join lateral (select book_settlement.candidate(x.id,p_month) as body) c
 left join lateral (select * from book_settlement.statement st where st.supplier_id=x.id and st.month=p_month order by st.revision desc limit 1) s on true
 left join book_settlement.release v on v.supplier_id=s.supplier_id and v.month=s.month and v.revision=s.revision);
end $$;
create function public.manga_prepare_statement(p_supplier uuid,p_month date,p_digest text,p_reconciliation text) returns integer language plpgsql security definer set search_path='' as $$
declare actor uuid; body jsonb; previous book_settlement.statement; r integer;begin
 actor:=book_settlement.require_reviewer();perform pg_advisory_xact_lock(hashtextextended(p_supplier::text||p_month::text,46072));
 body:=book_settlement.candidate(p_supplier,p_month);
 if body is null or p_digest is distinct from encode(sha256(convert_to(body::text,'UTF8')),'hex') or length(btrim(coalesce(p_reconciliation,''))) not between 1 and 300 then raise exception 'Candidate or evidence unavailable';end if;
 select * into previous from book_settlement.statement where supplier_id=p_supplier and month=p_month order by revision desc limit 1;
 if previous.digest=p_digest then return previous.revision;end if;
 r:=coalesce(previous.revision,0)+1;
 insert into book_settlement.statement(supplier_id,month,revision,body,digest,reconciliation_ref,prepared_by) values(p_supplier,p_month,r,body,p_digest,btrim(p_reconciliation),actor);
 return r;end $$;
create function public.manga_release_statement(p_supplier uuid,p_month date,p_revision integer,p_digest text,p_review text) returns void language plpgsql security definer set search_path='' as $$
declare actor uuid; s book_settlement.statement; body jsonb;begin
 actor:=book_settlement.require_reviewer();perform pg_advisory_xact_lock(hashtextextended(p_supplier::text||p_month::text,46072));
 select * into s from book_settlement.statement where supplier_id=p_supplier and month=p_month order by revision desc limit 1;
 body:=book_settlement.candidate(p_supplier,p_month);
 if s.revision is distinct from p_revision or s.digest is distinct from p_digest or s.prepared_by=actor or body is null or p_digest is distinct from encode(sha256(convert_to(body::text,'UTF8')),'hex') or length(btrim(coalesce(p_review,''))) not between 1 and 300 then raise exception 'Independent current review required';end if;
 insert into book_settlement.release(supplier_id,month,revision,reviewer,review_ref) values(p_supplier,p_month,p_revision,actor,btrim(p_review)) on conflict do nothing;
 if not exists(select 1 from book_settlement.release where supplier_id=p_supplier and month=p_month and revision=p_revision and reviewer=actor and review_ref=btrim(p_review)) then raise exception 'Release already recorded';end if;
end $$;
create function public.manga_my_statements(p_month date) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=auth.uid();begin
 if actor is null or not exists(select 1 from public.portal_accounts a join auth.users u on u.id=a.user_id where a.user_id=actor and a.status='active' and u.email_confirmed_at is not null and (a.account_type in ('creator','publisher') or exists(select 1 from public.supplier_relationships s where s.user_id=actor and s.supplier_type in ('creator','publisher') and s.status='completed'))) then raise insufficient_privilege;end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('revision',s.revision,'released_at',r.released_at,'rows',s.body->'rows') order by s.revision desc),'[]'::jsonb) from book_settlement.statement s join book_settlement.release r using(supplier_id,month,revision) where s.supplier_id=actor and s.month=p_month);
end $$;
revoke all on all functions in schema book_settlement from public,anon,authenticated,service_role;
revoke all on function public.manga_statement_review(date),public.manga_prepare_statement(uuid,date,text,text),public.manga_release_statement(uuid,date,integer,text,text),public.manga_my_statements(date) from public,anon,authenticated,service_role;
grant execute on function public.manga_statement_review(date),public.manga_prepare_statement(uuid,date,text,text),public.manga_release_statement(uuid,date,integer,text,text),public.manga_my_statements(date) to authenticated;
