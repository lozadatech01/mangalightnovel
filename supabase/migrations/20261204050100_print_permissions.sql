create or replace function staff_authority.scopes() returns text[] language sql immutable set search_path='' as $$select array['finance_report','disclosure_proposal','statement_review','payout_prepare','payout_authorize','payout_verify','commercial_rights','commercial_finance','commercial_routine','commercial_acceptance','commercial_payment']::text[]$$;
create or replace function staff_authority.state(p_user uuid,p_scope text) returns jsonb language sql stable security invoker set search_path='' set timezone='UTC' as $$select case p_scope when 'finance_report' then (select to_jsonb(d) from department_transport.finance_steward d where d.user_id=p_user)
when 'disclosure_proposal' then (select to_jsonb(d) from disclosure_review.delegation d where d.user_id=p_user and d.scope='proposal')
when 'statement_review' then (select to_jsonb(d) from book_settlement.reviewer d where d.user_id=p_user)
when 'payout_prepare' then (select to_jsonb(d) from book_settlement.payout_delegation d where d.user_id=p_user and d.scope='prepare')
when 'payout_authorize' then (select to_jsonb(d) from book_settlement.payout_delegation d where d.user_id=p_user and d.scope='authorize')
when 'payout_verify' then (select to_jsonb(d) from book_settlement.payout_delegation d where d.user_id=p_user and d.scope='verify')
when 'commercial_rights' then (select to_jsonb(d) from commercial_work.delegation d where d.user_id=p_user and d.scope='rights')
when 'commercial_finance' then (select to_jsonb(d) from commercial_work.delegation d where d.user_id=p_user and d.scope='finance')
when 'commercial_routine' then (select to_jsonb(d) from commercial_work.delegation d where d.user_id=p_user and d.scope='routine')
when 'commercial_acceptance' then (select to_jsonb(d) from commercial_work.delegation d where d.user_id=p_user and d.scope='acceptance')
when 'commercial_payment' then (select to_jsonb(d) from commercial_work.delegation d where d.user_id=p_user and d.scope='payment') else null end$$;
create or replace function staff_authority.apply_command(p_command jsonb) returns jsonb language plpgsql security invoker set search_path='' set timezone='UTC' as $$
declare p_id uuid;p_user uuid;p_scope text;p_action text;p_ref text;p_until timestamptz;p_deadline timestamptz;p_assigned timestamptz;prev jsonb;fp text;receipt_row staff_authority.receipt;outcome text;
begin
 if jsonb_typeof(p_command) is distinct from 'object' or not(p_command ?& array['id','target','assigned_at','scope','action','expected_digest','authority_ref','valid_until','apply_by']) or p_command-array['id','target','assigned_at','scope','action','expected_digest','authority_ref','valid_until','apply_by']<>'{}'::jsonb then raise exception 'Invalid command';end if;
 p_id:=(p_command->>'id')::uuid;p_user:=(p_command->>'target')::uuid;p_scope:=p_command->>'scope';p_action:=p_command->>'action';p_ref:=p_command->>'authority_ref';p_until:=(p_command->>'valid_until')::timestamptz;p_deadline:=(p_command->>'apply_by')::timestamptz;p_assigned:=(p_command->>'assigned_at')::timestamptz;
 if p_id is null or p_user is null or p_scope is null or not(p_scope=any(staff_authority.scopes())) or p_action is null or p_action not in ('grant','revoke') or p_deadline is null or p_assigned is null or length(btrim(coalesce(p_ref,''))) not between 1 and 200 or coalesce(p_command->>'expected_digest','') !~ '^[a-f0-9]{64}$' then raise exception 'Invalid command';end if;
 perform pg_advisory_xact_lock(395226,22);
 fp:=staff_authority.fingerprint(p_command);select * into receipt_row from staff_authority.receipt where id=p_id;
 if found then
 if receipt_row.command_digest is distinct from fp then raise exception 'Conflicting replay';end if;
 return jsonb_build_object('id',p_id,'digest',fp,'result',receipt_row.result,'recorded_at',receipt_row.recorded_at);end if;
 -- Same lock order as staff revocation: staff assignment then delegation rows.
 lock table public.staff_roles in share row exclusive mode;
 lock table department_transport.finance_steward in share row exclusive mode;
lock table disclosure_review.delegation in share row exclusive mode;
lock table book_settlement.reviewer in share row exclusive mode;
lock table book_settlement.payout_delegation in share row exclusive mode;
 lock table commercial_work.delegation in share row exclusive mode;
 prev:=staff_authority.state(p_user,p_scope);
 outcome:='rejected';
 if p_deadline>now() and p_deadline<=now()+interval '48 hours' and exists(select 1 from public.staff_roles s join auth.users u on u.id=s.user_id where s.user_id=p_user and s.role='dept_admin' and s.created_at=p_assigned and u.email_confirmed_at is not null)
 and staff_authority.fingerprint(prev)=p_command->>'expected_digest'
 and ((p_action='grant' and not staff_authority.active(prev) and (prev is null or prev->>'revoked_at' is not null or (prev->>'valid_until')::timestamptz<=now()) and p_until>now() and p_until<=now()+interval '90 days')
 or (p_action='revoke' and prev is not null and prev->>'revoked_at' is null and p_until is null)) then
 case p_scope when 'finance_report' then
 if p_action='grant' then
 insert into department_transport.finance_steward(user_id,mandate_ref,valid_from,valid_until,revoked_at) values(p_user,p_ref,statement_timestamp(),p_until,null)
 on conflict(user_id) do update set mandate_ref=excluded.mandate_ref,valid_from=excluded.valid_from,valid_until=excluded.valid_until,revoked_at=null;
 else update department_transport.finance_steward set revoked_at=statement_timestamp() where user_id=p_user and revoked_at is null;end if;
when 'disclosure_proposal' then
 if p_action='grant' then
 insert into disclosure_review.delegation(user_id,scope,authority_ref,valid_from,valid_until,revoked_at) values(p_user,'proposal',p_ref,statement_timestamp(),p_until,null)
 on conflict(user_id,scope) do update set authority_ref=excluded.authority_ref,valid_from=excluded.valid_from,valid_until=excluded.valid_until,revoked_at=null;
 else update disclosure_review.delegation set revoked_at=statement_timestamp() where user_id=p_user and scope='proposal' and revoked_at is null;end if;
when 'statement_review' then
 if p_action='grant' then
 insert into book_settlement.reviewer(user_id,delegation_ref,valid_from,valid_until,revoked_at) values(p_user,p_ref,statement_timestamp(),p_until,null)
 on conflict(user_id) do update set delegation_ref=excluded.delegation_ref,valid_from=excluded.valid_from,valid_until=excluded.valid_until,revoked_at=null;
 else update book_settlement.reviewer set revoked_at=statement_timestamp() where user_id=p_user and revoked_at is null;end if;
when 'payout_prepare' then
 if p_action='grant' then
 insert into book_settlement.payout_delegation(user_id,scope,authority_ref,valid_from,valid_until,revoked_at) values(p_user,'prepare',p_ref,statement_timestamp(),p_until,null)
 on conflict(user_id,scope) do update set authority_ref=excluded.authority_ref,valid_from=excluded.valid_from,valid_until=excluded.valid_until,revoked_at=null;
 else update book_settlement.payout_delegation set revoked_at=statement_timestamp() where user_id=p_user and scope='prepare' and revoked_at is null;end if;
when 'payout_authorize' then
 if p_action='grant' then
 insert into book_settlement.payout_delegation(user_id,scope,authority_ref,valid_from,valid_until,revoked_at) values(p_user,'authorize',p_ref,statement_timestamp(),p_until,null)
 on conflict(user_id,scope) do update set authority_ref=excluded.authority_ref,valid_from=excluded.valid_from,valid_until=excluded.valid_until,revoked_at=null;
 else update book_settlement.payout_delegation set revoked_at=statement_timestamp() where user_id=p_user and scope='authorize' and revoked_at is null;end if;
when 'payout_verify' then
 if p_action='grant' then
 insert into book_settlement.payout_delegation(user_id,scope,authority_ref,valid_from,valid_until,revoked_at) values(p_user,'verify',p_ref,statement_timestamp(),p_until,null)
 on conflict(user_id,scope) do update set authority_ref=excluded.authority_ref,valid_from=excluded.valid_from,valid_until=excluded.valid_until,revoked_at=null;
 else update book_settlement.payout_delegation set revoked_at=statement_timestamp() where user_id=p_user and scope='verify' and revoked_at is null;end if; when 'commercial_rights' then if p_action='grant' then insert into commercial_work.delegation(user_id,scope,authority_ref,valid_from,valid_until,revoked_at) values(p_user,'rights',p_ref,statement_timestamp(),p_until,null) on conflict(user_id,scope) do update set authority_ref=excluded.authority_ref,valid_from=excluded.valid_from,valid_until=excluded.valid_until,revoked_at=null;else update commercial_work.delegation set revoked_at=statement_timestamp() where user_id=p_user and scope='rights' and revoked_at is null;end if;
when 'commercial_finance' then if p_action='grant' then insert into commercial_work.delegation(user_id,scope,authority_ref,valid_from,valid_until,revoked_at) values(p_user,'finance',p_ref,statement_timestamp(),p_until,null) on conflict(user_id,scope) do update set authority_ref=excluded.authority_ref,valid_from=excluded.valid_from,valid_until=excluded.valid_until,revoked_at=null;else update commercial_work.delegation set revoked_at=statement_timestamp() where user_id=p_user and scope='finance' and revoked_at is null;end if;
when 'commercial_routine' then if p_action='grant' then insert into commercial_work.delegation(user_id,scope,authority_ref,valid_from,valid_until,revoked_at) values(p_user,'routine',p_ref,statement_timestamp(),p_until,null) on conflict(user_id,scope) do update set authority_ref=excluded.authority_ref,valid_from=excluded.valid_from,valid_until=excluded.valid_until,revoked_at=null;else update commercial_work.delegation set revoked_at=statement_timestamp() where user_id=p_user and scope='routine' and revoked_at is null;end if;
when 'commercial_acceptance' then if p_action='grant' then insert into commercial_work.delegation(user_id,scope,authority_ref,valid_from,valid_until,revoked_at) values(p_user,'acceptance',p_ref,statement_timestamp(),p_until,null) on conflict(user_id,scope) do update set authority_ref=excluded.authority_ref,valid_from=excluded.valid_from,valid_until=excluded.valid_until,revoked_at=null;else update commercial_work.delegation set revoked_at=statement_timestamp() where user_id=p_user and scope='acceptance' and revoked_at is null;end if;
when 'commercial_payment' then if p_action='grant' then insert into commercial_work.delegation(user_id,scope,authority_ref,valid_from,valid_until,revoked_at) values(p_user,'payment',p_ref,statement_timestamp(),p_until,null) on conflict(user_id,scope) do update set authority_ref=excluded.authority_ref,valid_from=excluded.valid_from,valid_until=excluded.valid_until,revoked_at=null;else update commercial_work.delegation set revoked_at=statement_timestamp() where user_id=p_user and scope='payment' and revoked_at is null;end if;
else raise exception 'Invalid scope';end case;
 outcome:='applied';end if;
 insert into staff_authority.receipt(id,command_digest,command,prior_state,result) values(p_id,fp,p_command,prev,outcome) returning * into receipt_row;
 return jsonb_build_object('id',p_id,'digest',fp,'result',receipt_row.result,'recorded_at',receipt_row.recorded_at);
end $$;
revoke all on all functions in schema staff_authority from public,anon,authenticated,service_role;