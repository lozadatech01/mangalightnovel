-- Current public catalog readiness is a non-metric basis for investigation only.
alter table department_cases.outgoing add column evidence_basis text not null default 'engagement' check (evidence_basis in ('engagement','catalog'));
create function department_cases.catalog_subjects() returns table(subject_ref text,title text,availability text) language sql stable set search_path='' as $catalog$
 select distinct on (v.work_id) v.work_id as subject_ref,v.title,'listed'::text as availability
 from book_sales.volumes v join book_sales.editions e using(volume_id)
 where statement_timestamp()>=e.sale_from and statement_timestamp()<e.sale_until and e.paused_at is null and book_sales.ready(e)
 order by v.work_id,v.volume_number,e.edition_id
$catalog$;
create function department_cases.case_packet(m date, subject text, basis text) returns jsonb language sql stable set search_path='' as $packet$
 select case when basis='engagement' then department_cases.current_packet(m)
 when basis='catalog' and m=date_trunc('month',statement_timestamp() at time zone 'Asia/Manila')::date then
  (select jsonb_build_object('dataset','catalog_readiness','period',m,'revision',1,'subject_ref',x.subject_ref,'title',x.title,'availability',x.availability)
   from department_cases.catalog_subjects() x where x.subject_ref=subject)
 end
$packet$;
revoke all on function department_cases.catalog_subjects() from public,anon,authenticated,service_role;
revoke all on function department_cases.case_packet(date,text,text) from public,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.department_submit_case(p_id uuid, p_month date, p_subject text, p_revision integer, p_rationale text, p_rights text, p_category text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare p jsonb; rec department_cases.outgoing; basis text;
begin
 perform department_cases.require_admin();
 if p_id is null or p_category is not null then raise exception 'Invalid case'; end if;
 select * into rec from department_cases.outgoing where id=p_id;
 if found then
  if rec.author=auth.uid() and rec.period=p_month and rec.subject_ref=p_subject and rec.evidence_revision=p_revision and rec.rationale=btrim(p_rationale) and rec.rights_inquiry=btrim(p_rights) then return p_id; end if;
  raise exception 'Conflicting request';
 end if;
 basis:=case when p_month=date_trunc('month',statement_timestamp() at time zone 'Asia/Manila')::date then 'catalog' else 'engagement' end;
 p:=department_cases.case_packet(p_month,p_subject,basis);
 if p is null or (p->>'revision')::integer is distinct from p_revision or (basis='engagement' and not exists(select 1 from jsonb_array_elements(p->'rows') x where x->>'work_id'=p_subject)) then raise exception 'Evidence no longer approved'; end if;
 insert into department_cases.outgoing(id,path,subject_ref,period,evidence_revision,evidence_digest,rationale,rights_inquiry,product_category,author,evidence_basis)
 values(p_id,'manga_to_anime',p_subject,p_month,p_revision,encode(sha256(convert_to(p::text,'UTF8')),'hex'),btrim(p_rationale),btrim(p_rights),null,auth.uid(),basis) on conflict(id) do nothing;
 if not exists(select 1 from department_cases.outgoing o where o.id=p_id and o.author=auth.uid() and o.period=p_month and o.subject_ref=p_subject and o.evidence_revision=p_revision and o.rationale=btrim(p_rationale) and o.rights_inquiry=btrim(p_rights)) then raise exception 'Conflicting request'; end if;
 return p_id;
end $function$;

CREATE OR REPLACE FUNCTION public.department_case_subjects(p_month date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare p jsonb;
begin
 perform department_cases.require_admin();
 if p_month=date_trunc('month',statement_timestamp() at time zone 'Asia/Manila')::date then
   return (select coalesce(jsonb_agg(jsonb_build_object('subject',x.subject_ref,'revision',1,'title',x.title,'availability',x.availability) order by x.title,x.subject_ref),'[]'::jsonb) from department_cases.catalog_subjects() x);
 end if;
 p:=department_cases.current_packet(p_month);
 return coalesce((select jsonb_agg(jsonb_build_object('subject',x->>'work_id','revision',p->'revision') order by x->>'work_id') from jsonb_array_elements(p->'rows') x),'[]'::jsonb);
end $function$;

CREATE OR REPLACE FUNCTION department_cases.approve_case(p_id uuid, p_approval uuid, p_reviewer text, p_review text, p_until timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare o department_cases.outgoing; p jsonb;
begin
 select * into strict o from department_cases.outgoing where id=p_id for update;
 p:=department_cases.case_packet(o.period,o.subject_ref,o.evidence_basis);
 if p is null or encode(sha256(convert_to(p::text,'UTF8')),'hex')<>o.evidence_digest or p_until<=now() or p_until>now()+interval '7 days' then raise exception 'Evidence or approval validity invalid'; end if;
 insert into department_cases.approval(case_id,approval_ref,reviewer_ref,review_ref,valid_until) values(p_id,p_approval,p_reviewer,p_review,p_until);
end $function$;

CREATE OR REPLACE FUNCTION department_cases.export_case(p_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select jsonb_build_object('source_case',o.id,'revision',1,'path',o.path,'subject_ref',o.subject_ref,'period',o.period,'evidence_revision',o.evidence_revision,'evidence_digest',o.evidence_digest,'rationale',o.rationale,'rights_inquiry',o.rights_inquiry,'product_category',o.product_category,'approval_ref',a.approval_ref,'approved_until',a.valid_until)
 || case when o.evidence_basis='catalog' then jsonb_build_object('catalog_evidence',department_cases.case_packet(o.period,o.subject_ref,o.evidence_basis)) else '{}'::jsonb end
 from department_cases.outgoing o join department_cases.approval a on a.case_id=o.id
 where o.id=p_id and a.revoked_at is null and now()<a.valid_until and o.evidence_digest=encode(sha256(convert_to(department_cases.case_packet(o.period,o.subject_ref,o.evidence_basis)::text,'UTF8')),'hex')
$function$;

CREATE OR REPLACE FUNCTION public.disclosure_review_queue()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
 SET "TimeZone" TO 'UTC'
AS $function$
begin
 if not (disclosure_review.allowed('proposal')) then raise insufficient_privilege;end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('kind',x.kind,'id',x.id,'subject',x.subject,'body',x.body,'digest',encode(sha256(convert_to(x.body::text,'UTF8')),'hex'),'approved_at',x.approved_at,'valid_until',x.valid_until,'revoked_at',x.revoked_at,'can_approve',x.author<>auth.uid() and x.ready and x.approved_at is null,'can_withdraw',x.author<>auth.uid() and x.approved_at is not null and x.revoked_at is null) order by x.approved_at nulls first,x.id),'[]'::jsonb)
 from (select * from (select 'proposal'::text as kind,x.id as id,x.subject_ref as subject,to_jsonb(x)-'author' as body,x.author as author,coalesce(department_cases.case_packet(x.period,x.subject_ref,x.evidence_basis) is not null and x.evidence_digest=encode(sha256(convert_to(department_cases.case_packet(x.period,x.subject_ref,x.evidence_basis)::text,'UTF8')),'hex'),false) as ready,a.approved_at,a.valid_until,a.revoked_at from department_cases.outgoing x left join department_cases.approval a on a.case_id=x.id where disclosure_review.allowed('proposal') and (true)) candidates order by approved_at nulls first,id limit 100) x);
end $function$;

CREATE OR REPLACE FUNCTION public.disclosure_review_action(p_kind text, p_id uuid, p_action text, p_digest text, p_review text, p_until timestamp with time zone, p_approved_at timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
 SET "TimeZone" TO 'UTC'
AS $function$
declare actor uuid:=auth.uid();origin uuid;packet jsonb;ready boolean;
begin
 if not disclosure_review.allowed(p_kind) then raise insufficient_privilege;end if;
 if p_id is null or p_action is null or p_action not in ('approve','withdraw') or length(btrim(coalesce(p_review,''))) not between 1 and 300 or (p_action='approve' and (p_until is null or p_until<=now() or p_until>now()+interval '7 days')) then raise exception 'Invalid review';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_kind||p_id::text,3917));
 if p_kind='proposal' then
 select x.author,to_jsonb(x)-'author',coalesce(department_cases.case_packet(x.period,x.subject_ref,x.evidence_basis) is not null and x.evidence_digest=encode(sha256(convert_to(department_cases.case_packet(x.period,x.subject_ref,x.evidence_basis)::text,'UTF8')),'hex'),false) into origin,packet,ready from department_cases.outgoing x where x.id=p_id and (true);
 if not found or origin=actor then raise insufficient_privilege;end if;
 if p_action='approve' then
 if not ready or packet is null or p_digest is distinct from encode(sha256(convert_to(packet::text,'UTF8')),'hex') then raise exception 'Current evidence required';end if;
 perform department_cases.approve_case(p_id,gen_random_uuid(),actor::text,btrim(p_review),p_until);
 else
 update department_cases.approval set revoked_at=statement_timestamp() where case_id=p_id and revoked_at is null and approved_at=p_approved_at;
 if not found then raise exception 'Release changed';end if;
 end if;
 end if;
 insert into disclosure_review.audit(scope,case_id,actor,action,review_ref) values(p_kind,p_id,actor,p_action,btrim(p_review));
end $function$;

CREATE OR REPLACE FUNCTION public.department_outgoing_cases()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 perform department_cases.require_admin();
 return (select coalesce(jsonb_agg(jsonb_build_object('id',o.id,'subject',o.subject_ref,'period',o.period,'submitted_at',o.submitted_at,'evidence_revision',o.evidence_revision,'evidence_basis',o.evidence_basis,'approved',department_cases.export_case(o.id) is not null,'hq_received_at',a.received_at,'hq_outcome',a.outcome,'hq_decided_at',a.decided_at) order by o.submitted_at desc),'[]'::jsonb)
 from (select * from department_cases.outgoing order by submitted_at desc limit 100) o left join department_cases.hq_receipt a on a.case_id=o.id);
end $function$;
