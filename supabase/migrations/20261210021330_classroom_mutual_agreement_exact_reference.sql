create or replace function book_sales.require_digital_agreement() returns trigger language plpgsql set search_path to '' as $$
declare p book_sales.digital_delivery_plan; a book_sales.digital_agreement; expected text; demo boolean;
begin
 select * into p from book_sales.digital_delivery_plan where item_id=new.item_id and revision=new.revision for update;
 if not found then return new;end if;
 select * into a from book_sales.digital_agreement where item_id=new.item_id and revision=new.revision order by sequence desc limit 1;
 expected:='digital-agreement/'||a.id::text;
 if new.terms_ref like 'school-demo/%' then
   demo:=new.rights_ref like 'school-demo/original/%' and a.response_note='Classroom simulation only; no external rights transfer or actual funds.'
   and (select count(*) from auth.users where id in (a.proposed_by,a.responded_by,new.publisher_id) and raw_app_meta_data->>'loxada_demo'='true' and email_confirmed_at is not null)=3
   and exists(select 1 from supply_work.revisions r where r.item_id=new.item_id and r.revision=new.revision and r.fields->>'claim_evidence' like 'SCHOOL DEMO original classroom miniature;%');
   if demo is distinct from true then raise exception 'Explicit classroom-only agreement required';end if;
   expected:='school-demo/'||expected;
 end if;
 if a.id is null or a.response is distinct from 'accepted' or a.source_fingerprint is distinct from p.source_fingerprint
 or a.responded_by is distinct from (select owner_id from supply_work.items where id=new.item_id)
 or (new.item_net,new.unit_tax,new.sale_from,new.sale_until) is distinct from (a.net,a.tax,a.sale_from,a.sale_until)
 or new.terms_ref is distinct from expected then raise exception 'Accept the current exact publishing agreement before release approval';end if;
 return new;
end $$;
revoke all on function book_sales.require_digital_agreement() from public,anon,authenticated,service_role;
