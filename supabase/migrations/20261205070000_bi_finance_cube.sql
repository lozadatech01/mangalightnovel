-- Slice 11D: bounded, role-gated approved finance facts, no new source or approval.
create function public.manga_bi_finance_cube()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb:='[]'::jsonb; m date; r department_transport.finance_release; packet jsonb; facts jsonb; state text;
begin
 perform commercial_work.admin();
 for m in select x::date from generate_series(date_trunc('month',statement_timestamp() at time zone 'Asia/Manila')-interval '6 months',date_trunc('month',statement_timestamp() at time zone 'Asia/Manila')-interval '1 month',interval '1 month') x loop
  select * into r from department_transport.finance_release where month=m order by revision desc limit 1;
  packet:=null;facts:='[]'::jsonb;
  if r.revision is null then state:='not_approved';
  elsif r.revoked_at is not null then state:='withdrawn';
  elsif r.expires_at<=statement_timestamp() then state:='expired';
  elsif r.approved_from>statement_timestamp() then state:='scheduled';
  else
   packet:=department_transport.approved_finance_month(m,r.revision,r.digest);
   if packet is null then state:='source_changed';
   elsif packet->>'dataset' is distinct from 'manga_book_sales_monthly' or packet->>'month' is distinct from m::text or packet->>'revision' is distinct from r.revision::text or jsonb_typeof(packet->'rows') is distinct from 'array' then state:='invalid';
   elsif packet->>'coverage' in ('no_data','withheld') and jsonb_array_length(packet->'rows')=0 then state:=packet->>'coverage';
   elsif packet->>'coverage'='released' and jsonb_array_length(packet->'rows') between 1 and 500 then
    state:='released';
    select coalesce(jsonb_agg(jsonb_build_object('volume_id',x->>'volume_id','format',x->>'format','units_delivered',x->>'units_delivered','earned_sales_centavos',x->>'earned_sales_centavos','sales_credit_centavos',x->>'sales_credit_centavos','cash_refund_centavos',x->>'cash_refund_centavos','label',(select v.title||' · Vol. '||v.volume_number from book_sales.volumes v where v.volume_id::text=x->>'volume_id')) order by x->>'volume_id',x->>'format'), '[]'::jsonb) into facts from jsonb_array_elements(packet->'rows') x;
   elsif packet->>'coverage'='released' and jsonb_array_length(packet->'rows')>500 then state:='too_large';
   else state:='invalid';end if;
  end if;
  result:=result||jsonb_build_array(jsonb_build_object('month',m,'status',state,'revision',r.revision,'through_time',r.through_time,'rows',facts));
 end loop;
 return result;
end $$;
revoke all on function public.manga_bi_finance_cube() from public,anon,authenticated,service_role;
grant execute on function public.manga_bi_finance_cube() to authenticated;
