-- Two-person payout: one prepares, the other authorizes and records external execution;
-- the preparer may independently reconcile, but cannot reconcile their own execution.
create table book_settlement.payout_execution(
 request_id uuid primary key references book_settlement.payout_authorization,
 executed_by uuid not null,provider_ref text not null unique check(length(btrim(provider_ref)) between 1 and 300),
 amount bigint not null check(amount>0),executed_at timestamptz not null,
 execution_ref text not null check(length(btrim(execution_ref)) between 1 and 300),
 recorded_at timestamptz not null default statement_timestamp()
);
alter table book_settlement.payout_execution enable row level security;
revoke all on book_settlement.payout_execution from public,anon,authenticated,service_role;
create function public.manga_record_payout_execution(p_id uuid,p_amount bigint,p_provider text,p_evidence text,p_at timestamptz) returns void language plpgsql security definer set search_path='' as $$
declare actor_id uuid:=auth.uid();q book_settlement.payout_request;v book_settlement.payout_authorization;
begin
 if not book_settlement.payout_allowed(actor_id,'authorize') then raise insufficient_privilege;end if;
 select * into strict q from book_settlement.payout_request where id=p_id for update;
 select * into strict v from book_settlement.payout_authorization where request_id=p_id;
 if actor_id is distinct from v.actor or actor_id in (q.prepared_by,q.supplier_id) or p_amount is distinct from q.amount or p_at is null or p_at<v.authorized_at or p_at>q.expires_at or p_at>now() or exists(select 1 from book_settlement.payout_resolution z where z.request_id=p_id or z.provider_ref=p_provider) then raise exception 'Exact authorized external transfer required';end if;
 insert into book_settlement.payout_execution(request_id,executed_by,provider_ref,amount,executed_at,execution_ref) values(p_id,actor_id,btrim(p_provider),p_amount,p_at,btrim(p_evidence));
end $$;
revoke all on function public.manga_record_payout_execution(uuid,bigint,text,text,timestamptz) from public,anon,authenticated,service_role;
grant execute on function public.manga_record_payout_execution(uuid,bigint,text,text,timestamptz) to authenticated;
create or replace function public.manga_resolve_payout(p_id uuid,p_outcome text,p_amount bigint,p_provider text,p_evidence text,p_confirmed_at timestamptz) returns void language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid();q book_settlement.payout_request;v book_settlement.payout_authorization;e book_settlement.payout_execution;begin
 if not book_settlement.payout_allowed(actor,'verify') then raise insufficient_privilege;end if;
 select * into strict q from book_settlement.payout_request where id=p_id for update;perform pg_advisory_xact_lock(hashtextextended(q.supplier_id::text,41201));select * into v from book_settlement.payout_authorization where request_id=p_id;
 if actor=q.supplier_id or (v.request_id is null and actor=q.prepared_by) or actor=v.actor or length(btrim(coalesce(p_evidence,''))) not between 1 and 300 or p_outcome is null or p_outcome not in ('confirmed','cancelled') then raise exception 'Independent resolution required';end if;
 select * into e from book_settlement.payout_execution where request_id=p_id;
 if p_outcome='confirmed' then
 if e.request_id is null or e.executed_by=actor or p_provider is distinct from e.provider_ref or p_confirmed_at is distinct from e.executed_at or p_amount is distinct from e.amount then raise exception 'Independent matched execution evidence required';end if;
 if v.request_id is null or p_amount is distinct from q.amount or p_confirmed_at is null or p_confirmed_at<v.authorized_at or p_confirmed_at>q.expires_at or p_confirmed_at>now() or length(btrim(coalesce(p_provider,''))) not between 1 and 300 then raise exception 'Matched authorized payment required';end if;
 insert into book_settlement.payout_resolution(request_id,actor,outcome,provider_ref,evidence_ref,amount,confirmed_at) values(p_id,actor,p_outcome,btrim(p_provider),btrim(p_evidence),p_amount,p_confirmed_at);
 else
 -- Cancellation means an independent reconciliation verified that no transfer occurred.
 if e.request_id is not null or p_amount is distinct from 0::bigint or p_provider is not null or p_confirmed_at is not null then raise exception 'Invalid cancellation';end if;
 insert into book_settlement.payout_resolution(request_id,actor,outcome,evidence_ref,amount) values(p_id,actor,p_outcome,btrim(p_evidence),0);
 end if;
end $$;

create or replace function public.manga_payout_workspace() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare viewer_id uuid:=auth.uid();m date:=(date_trunc('month',now() at time zone 'Asia/Manila')-interval '1 month')::date;
begin
 if not (book_settlement.payout_allowed(viewer_id,'prepare') or book_settlement.payout_allowed(viewer_id,'authorize') or book_settlement.payout_allowed(viewer_id,'verify')) then raise insufficient_privilege;end if;
 return jsonb_build_object('month',m,'scopes',(select coalesce(jsonb_agg(scope),'[]'::jsonb) from book_settlement.payout_delegation where user_id=viewer_id and book_settlement.payout_allowed(viewer_id,scope)),
 'suppliers',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'name',a.display_name,'snapshot',c.body,'digest',encode(sha256(convert_to(c.body::text,'UTF8')),'hex'),'pending',exists(select 1 from book_settlement.payout_request q where q.supplier_id=x.id and not exists(select 1 from book_settlement.payout_resolution z where z.request_id=q.id))) order by a.display_name,x.id),'[]'::jsonb) from (select distinct supplier_id as id from book_settlement.statement) x left join public.portal_accounts a on a.user_id=x.id cross join lateral (select book_settlement.payout_snapshot(x.id,m) as body) c),
 'requests',(select coalesce(jsonb_agg(jsonb_build_object('id',q.id,'supplier',a.display_name,'month',q.through_month,'amount',q.amount,'expires_at',q.expires_at,'payee_ref',q.payee_review_ref,'prepared_by_me',q.prepared_by=viewer_id,'authorized_by_me',v.actor=viewer_id,'authorized_at',v.authorized_at,'execution_recorded',e.request_id is not null,'executed_by_me',e.executed_by=viewer_id,'current',q.expires_at>now() and q.digest=encode(sha256(convert_to(book_settlement.payout_snapshot(q.supplier_id,q.through_month)::text,'UTF8')),'hex'),'outcome',z.outcome,'confirmed_at',z.confirmed_at,'provider_ref',z.provider_ref) order by q.prepared_at desc),'[]'::jsonb) from (select * from book_settlement.payout_request order by prepared_at desc limit 100) q left join public.portal_accounts a on a.user_id=q.supplier_id left join book_settlement.payout_authorization v on v.request_id=q.id left join book_settlement.payout_resolution z on z.request_id=q.id left join book_settlement.payout_execution e on e.request_id=q.id));
end $$;

