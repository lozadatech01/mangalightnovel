-- Verified Manila-period source facts and reconciliation history for local commercial reports.
create view manga_analytics.commercial_events with(security_invoker=true) as
select x.event_id::text as reference, 'sale'::text as kind, x.earned_at as event_at,
       x.volume_id,x.edition_id,x.format,x.units::bigint as units,x.item_net_centavos as amount
from book_sales.earned_lines x
union all
select x.credit_id::text,'credit',x.effective_at,e.volume_id,e.edition_id,e.format,0,x.item_net_centavos
from book_sales.sale_credits x join book_sales.orders o using(order_id) join book_sales.editions e using(edition_id)
union all
select x.refund_id::text,'cash_refund',x.confirmed_at,e.volume_id,e.edition_id,e.format,0,x.amount_centavos
from book_sales.refunds x join book_sales.orders o using(order_id) join book_sales.editions e using(edition_id);
revoke all on manga_analytics.commercial_events from public,anon,authenticated,service_role;

create function manga_analytics.commercial_digest(p_day date) returns text
language sql stable security invoker set search_path='' as $$
  select encode(sha256(convert_to(coalesce(string_agg(encode(sha256(convert_to(
      (to_jsonb(e)-'event_at' || jsonb_build_object('utc', e.event_at at time zone 'UTC'))::text,
      'UTF8')),'hex'),'' order by e.kind collate "C",e.reference collate "C",to_jsonb(e)::text collate "C"),''),'UTF8')),'hex')
  from manga_analytics.commercial_events e where e.event_at >= p_day::timestamp at time zone 'Asia/Manila'
    and e.event_at < (p_day+1)::timestamp at time zone 'Asia/Manila';
$$;
create table manga_analytics.commercial_close (
  day date not null,revision integer not null check(revision>0), digest text not null check(digest~'^[0-9a-f]{64}$'),
  reconciliation_ref text not null check(length(trim(reconciliation_ref)) between 1 and 300),
  closed_at timestamptz not null default statement_timestamp(), revoked_at timestamptz,
  primary key(day,revision)
);
revoke all on manga_analytics.commercial_close from public,anon,authenticated,service_role;
create function manga_analytics.close_commercial_day(p_day date,p_digest text,p_evidence text) returns integer
language plpgsql security invoker set search_path='' as $$
declare prev manga_analytics.commercial_close;
begin
  if p_day is null or p_day >= (statement_timestamp() at time zone 'Asia/Manila')::date then raise exception 'Select a completed Manila day'; end if;
  perform pg_advisory_xact_lock(40261,p_day-date '2000-01-01');
  if p_digest is distinct from manga_analytics.commercial_digest(p_day) then raise exception 'Source facts have changed'; end if;
  select * into prev from manga_analytics.commercial_close where day=p_day order by revision desc limit 1;
  if prev.digest=p_digest and prev.reconciliation_ref=p_evidence and prev.revoked_at is null then return prev.revision; end if;
  insert into manga_analytics.commercial_close(day,revision,digest,reconciliation_ref)
    values(p_day,coalesce(prev.revision,0)+1,p_digest,p_evidence);
  return coalesce(prev.revision,0)+1;
end $$;
create function manga_analytics.commercial_covered(p_from date,p_to date) returns boolean
language sql stable security invoker set search_path='' as $$
  select p_from<=p_to and not exists (
    select from generate_series(0,p_to-p_from) n
    left join lateral (select c.* from manga_analytics.commercial_close c where c.day=p_from+n order by c.revision desc limit 1) c on true
    where c.day is null or c.revoked_at is not null or c.digest is distinct from manga_analytics.commercial_digest(p_from+n)
  );
$$;
revoke all on function manga_analytics.commercial_digest(date), manga_analytics.close_commercial_day(date,text,text),
 manga_analytics.commercial_covered(date,date) from public,anon,authenticated,service_role;

create function public.printed_edition_report(p_edition uuid,p_from date,p_to date) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare catalog jsonb; covered boolean; daily jsonb;
begin
  if not exists(select 1 from public.staff_roles s join auth.users u on u.id=s.user_id where s.user_id=auth.uid() and s.role='dept_admin' and u.email_confirmed_at is not null) then raise insufficient_privilege; end if;
  select coalesce(jsonb_agg(jsonb_build_object('id',e.edition_id,'work',v.work_id,'title',w.title,'volume',v.volume_number,'volume_id',v.volume_id,'revision',e.offer_revision)
    order by v.title,v.volume_number,e.edition_id),'[]') into catalog from book_sales.editions e
    join book_sales.volumes v using(volume_id) join manga_analytics.dim_work w on w.work_id=v.work_id where e.format='print';
  if p_from is null or p_to is null or p_from>p_to or p_to-p_from>365 then raise exception 'Choose an inclusive range up to 366 days'; end if;
  if p_edition is null or not exists(select 1 from book_sales.editions where edition_id=p_edition and format='print')
  then return jsonb_build_object('catalog',catalog,'coverage','select'); end if;
  covered:=manga_analytics.commercial_covered(p_from,p_to);
  if covered then
    with sums as (
      select (event_at at time zone 'Asia/Manila')::date as day,
        sum(units) filter(where kind='sale') as units, sum(amount) filter(where kind='sale') as earned,
        sum(amount) filter(where kind='credit') as credits
      from manga_analytics.commercial_events where edition_id=p_edition and format='print'
        and event_at >= p_from::timestamp at time zone 'Asia/Manila' and event_at < (p_to+1)::timestamp at time zone 'Asia/Manila'
      group by 1)
    select jsonb_agg(jsonb_build_object('day',p_from+n,'units',coalesce(s.units,0)::text,'earned',coalesce(s.earned,0)::text,'credits',coalesce(s.credits,0)::text) order by n)
    into daily from generate_series(0,p_to-p_from) n left join sums s on s.day=p_from+n;
  end if;
  return jsonb_build_object('catalog',catalog,'coverage',case when covered then 'verified' else 'unavailable' end,'rows',daily);
end $$;
revoke all on function public.printed_edition_report(uuid,date,date) from public,anon,authenticated,service_role;
grant execute on function public.printed_edition_report(uuid,date,date) to authenticated;
