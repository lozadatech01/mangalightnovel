-- Local opportunity proposals; no direct browser-to-HQ writes.
create schema department_cases;
revoke all on schema department_cases from public,anon,authenticated,service_role;
create table department_cases.outgoing(
 id uuid primary key, path text not null check(path='manga_to_anime'), subject_ref text not null check(length(btrim(subject_ref)) between 1 and 160),
 period date not null check(extract(day from period)=1), evidence_revision integer not null check(evidence_revision>0),
 evidence_digest text not null check(evidence_digest ~ '^[a-f0-9]{64}$'),
 rationale text not null check(length(btrim(rationale)) between 1 and 500), rights_inquiry text not null check(length(btrim(rights_inquiry)) between 1 and 240),
 product_category text check(product_category is null), author uuid not null, submitted_at timestamptz not null default statement_timestamp()
);
create table department_cases.approval(
 case_id uuid primary key references department_cases.outgoing, approval_ref uuid not null unique,
 reviewer_ref text not null check(length(btrim(reviewer_ref)) between 1 and 160),
 review_ref text not null check(length(btrim(review_ref)) between 1 and 200),
 approved_at timestamptz not null default statement_timestamp(), valid_until timestamptz not null,
 revoked_at timestamptz, check(valid_until>approved_at)
);
alter table department_cases.outgoing enable row level security;
alter table department_cases.approval enable row level security;
revoke all on all tables in schema department_cases from public,anon,authenticated,service_role;
create function department_cases.require_admin() returns void language plpgsql stable security invoker set search_path='' as $$
begin
 if not exists(select 1 from public.staff_roles s join auth.users u on u.id=s.user_id where s.user_id=auth.uid() and s.role='dept_admin' and u.email_confirmed_at is not null) then raise insufficient_privilege; end if;
end $$;
create function department_cases.current_packet(m date) returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare p jsonb;
begin
 if m is null or extract(day from m)<>1 or m>=date_trunc('month',statement_timestamp() at time zone 'Asia/Manila')::date then return null; end if;
 p:=manga_analytics.engagement_export_candidate(m);
 if p->>'dataset' is distinct from 'manga_title_engagement_monthly' or p->>'coverage' is distinct from 'released' or not exists(
 select 1 from manga_analytics.transfer_release a where a.month=m and a.revision=(p->>'revision')::integer and a.digest=encode(sha256(convert_to(p::text,'UTF8')),'hex') and a.revoked_at is null and now()>=a.valid_from and now()<a.valid_until) then return null; end if;
 return p;
end $$;
create function public.department_case_subjects(p_month date) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare p jsonb;
begin
 perform department_cases.require_admin(); p:=department_cases.current_packet(p_month);
 return coalesce((select jsonb_agg(jsonb_build_object('subject',x->>'work_id','revision',p->'revision') order by x->>'work_id') from jsonb_array_elements(p->'rows') x),'[]'::jsonb);
end $$;
create function public.department_submit_case(p_id uuid,p_month date,p_subject text,p_revision integer,p_rationale text,p_rights text,p_category text default null) returns uuid
language plpgsql security definer set search_path='' as $$
declare p jsonb; rec department_cases.outgoing;
begin
 perform department_cases.require_admin();
 if p_id is null or p_category is not null then raise exception 'Invalid case'; end if;
 select * into rec from department_cases.outgoing where id=p_id;
 if found then
  if rec.author=auth.uid() and rec.period=p_month and rec.subject_ref=p_subject and rec.evidence_revision=p_revision and rec.rationale=btrim(p_rationale) and rec.rights_inquiry=btrim(p_rights) then return p_id; end if;
  raise exception 'Conflicting request';
 end if;
 p:=department_cases.current_packet(p_month);
 if p is null or (p->>'revision')::integer is distinct from p_revision or not exists(select 1 from jsonb_array_elements(p->'rows') x where x->>'work_id'=p_subject) then raise exception 'Evidence no longer approved'; end if;
 insert into department_cases.outgoing(id,path,subject_ref,period,evidence_revision,evidence_digest,rationale,rights_inquiry,product_category,author)
 values(p_id,'manga_to_anime',p_subject,p_month,p_revision,encode(sha256(convert_to(p::text,'UTF8')),'hex'),btrim(p_rationale),btrim(p_rights),null,auth.uid()) on conflict(id) do nothing;
 if not exists(select 1 from department_cases.outgoing o where o.id=p_id and o.author=auth.uid() and o.period=p_month and o.subject_ref=p_subject and o.evidence_revision=p_revision and o.rationale=btrim(p_rationale) and o.rights_inquiry=btrim(p_rights)) then raise exception 'Conflicting request'; end if;
 return p_id;
end $$;
-- Only the trusted Steward operator can register an independently verified case release.
-- Review reference must cover exact case, source digest, recipient, purpose, privacy and expiry.
create function department_cases.approve_case(p_id uuid,p_approval uuid,p_reviewer text,p_review text,p_until timestamptz) returns void language plpgsql security invoker set search_path='' as $$
declare o department_cases.outgoing; p jsonb;
begin
 select * into strict o from department_cases.outgoing where id=p_id for update;
 p:=department_cases.current_packet(o.period);
 if p is null or encode(sha256(convert_to(p::text,'UTF8')),'hex')<>o.evidence_digest or p_until<=now() or p_until>now()+interval '7 days' then raise exception 'Evidence or approval validity invalid'; end if;
 insert into department_cases.approval(case_id,approval_ref,reviewer_ref,review_ref,valid_until) values(p_id,p_approval,p_reviewer,p_review,p_until);
end $$;
create function department_cases.export_case(p_id uuid) returns jsonb language sql stable security invoker set search_path='' as $$
 select jsonb_build_object('source_case',o.id,'revision',1,'path',o.path,'subject_ref',o.subject_ref,'period',o.period,'evidence_revision',o.evidence_revision,'evidence_digest',o.evidence_digest,'rationale',o.rationale,'rights_inquiry',o.rights_inquiry,'product_category',o.product_category,'approval_ref',a.approval_ref,'approved_until',a.valid_until)
 from department_cases.outgoing o join department_cases.approval a on a.case_id=o.id
 where o.id=p_id and a.revoked_at is null and now()<a.valid_until and o.evidence_digest=encode(sha256(convert_to(department_cases.current_packet(o.period)::text,'UTF8')),'hex')
$$;
create function public.department_outgoing_cases() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 perform department_cases.require_admin();
 return (select coalesce(jsonb_agg(jsonb_build_object('id',o.id,'subject',o.subject_ref,'period',o.period,'submitted_at',o.submitted_at,'evidence_revision',o.evidence_revision,'approved',department_cases.export_case(o.id) is not null) order by o.submitted_at desc),'[]'::jsonb) from (select * from department_cases.outgoing order by submitted_at desc limit 100) o);
end $$;
revoke all on all functions in schema department_cases from public,anon,authenticated,service_role;
revoke all on function public.department_case_subjects(date),public.department_submit_case(uuid,date,text,integer,text,text,text),public.department_outgoing_cases() from public,anon,authenticated,service_role;
grant execute on function public.department_case_subjects(date),public.department_submit_case(uuid,date,text,integer,text,text,text),public.department_outgoing_cases() to authenticated;
