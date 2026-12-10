-- Signed HQ polling; exact approved proposal packages and delivery metadata only.
create table department_cases.hq_receipt(
 case_id uuid primary key references department_cases.outgoing,
 approval_ref uuid not null references department_cases.approval(approval_ref),
 hq_case uuid not null unique,
 received_at timestamptz not null,
 outcome text check(outcome in ('investigate','return','decline')),
 decided_at timestamptz,
 last_confirmed_at timestamptz not null default statement_timestamp(),
 check ((outcome is null)=(decided_at is null)),
 check (decided_at is null or decided_at>=received_at)
);
alter table department_cases.hq_receipt enable row level security;
revoke all on department_cases.hq_receipt from public,anon,authenticated,service_role;

create function public.department_case_exchange(p_project text,p_action text,p_payload jsonb,p_expires bigint,p_signature text)
returns jsonb language plpgsql strict security definer set search_path='' as $$
declare k bytea; message text; cursor_id uuid; a jsonb; result jsonb; existing department_cases.hq_receipt; epoch_now bigint:=floor(extract(epoch from statement_timestamp()))::bigint; row_id uuid;
begin
 if p_action<>'source_scan' or p_signature !~ '^[0-9a-f]{128}$' or p_expires<=epoch_now or p_expires>epoch_now+120 or octet_length(p_payload::text)>40000 then return null; end if;
 select verify_key into k from department_transport.hq_verifier where project_ref=p_project and project_ref='tmqtsurxfkbftnijxxot';
 if not found then return null; end if;
 message:=concat_ws('|','loxada-case-exchange-v1',p_project,p_action,encode(sha256(convert_to(p_payload::text,'UTF8')),'hex'),p_expires);
 if not pgsodium.crypto_sign_verify_detached(decode(p_signature,'hex'),convert_to(message,'UTF8'),k) then return null; end if;
 if jsonb_typeof(p_payload) is distinct from 'object' or not(p_payload ?& array['after','feedback']) or p_payload-array['after','feedback']<>'{}'::jsonb or jsonb_typeof(p_payload->'feedback') is distinct from 'array' or jsonb_array_length(p_payload->'feedback')>20 then raise exception 'Invalid exchange'; end if;
 cursor_id:=(p_payload->>'after')::uuid;
 for a in select value from jsonb_array_elements(p_payload->'feedback') loop
  if jsonb_typeof(a) is distinct from 'object' or not(a ?& array['case_id','approval_ref','hq_case','received_at','outcome','decided_at']) or a-array['case_id','approval_ref','hq_case','received_at','outcome','decided_at']<>'{}'::jsonb then raise exception 'Invalid feedback'; end if;
  row_id:=(a->>'case_id')::uuid;
  if not exists(select 1 from department_cases.approval x where x.case_id=row_id and x.approval_ref=(a->>'approval_ref')::uuid) or (a->>'received_at')::timestamptz>statement_timestamp()+interval '10 seconds' or (a->>'decided_at')::timestamptz>statement_timestamp()+interval '10 seconds' then raise exception 'Unknown receipt'; end if;
  insert into department_cases.hq_receipt(case_id,approval_ref,hq_case,received_at,outcome,decided_at)
   values(row_id,(a->>'approval_ref')::uuid,(a->>'hq_case')::uuid,(a->>'received_at')::timestamptz,a->>'outcome',(a->>'decided_at')::timestamptz)
   on conflict(case_id) do update set outcome=coalesce(department_cases.hq_receipt.outcome,excluded.outcome),decided_at=coalesce(department_cases.hq_receipt.decided_at,excluded.decided_at),last_confirmed_at=statement_timestamp()
   where department_cases.hq_receipt.hq_case=excluded.hq_case and department_cases.hq_receipt.approval_ref=excluded.approval_ref and department_cases.hq_receipt.received_at=excluded.received_at
   and (department_cases.hq_receipt.outcome is null or excluded.outcome is null or (department_cases.hq_receipt.outcome=excluded.outcome and department_cases.hq_receipt.decided_at=excluded.decided_at));
  if not found then raise exception 'Conflicting receipt'; end if;
 end loop;
 select coalesce(jsonb_agg(jsonb_build_object('case_id',x.case_id,'approval_ref',x.approval_ref,'packet',department_cases.export_case(x.case_id)) order by x.case_id),'[]'::jsonb) into result
 from (select case_id,approval_ref from department_cases.approval where cursor_id is null or case_id>cursor_id order by case_id limit 20) x;
 return jsonb_build_object('version',1,'project',p_project,'action',p_action,'observed_at',statement_timestamp(),'rows',result);
end $$;
revoke all on function public.department_case_exchange(text,text,jsonb,bigint,text) from public,anon,authenticated,service_role;
grant execute on function public.department_case_exchange(text,text,jsonb,bigint,text) to anon;

create or replace function public.department_outgoing_cases() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 perform department_cases.require_admin();
 return (select coalesce(jsonb_agg(jsonb_build_object('id',o.id,'subject',o.subject_ref,'period',o.period,'submitted_at',o.submitted_at,'evidence_revision',o.evidence_revision,'approved',department_cases.export_case(o.id) is not null,'hq_received_at',a.received_at,'hq_outcome',a.outcome,'hq_decided_at',a.decided_at) order by o.submitted_at desc),'[]'::jsonb)
 from (select * from department_cases.outgoing order by submitted_at desc limit 100) o left join department_cases.hq_receipt a on a.case_id=o.id);
end $$;
revoke all on function public.department_outgoing_cases() from public,anon,authenticated,service_role;
grant execute on function public.department_outgoing_cases() to authenticated;
