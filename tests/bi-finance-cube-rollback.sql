-- Synthetic scenario, rollback by default; never run as a production seed.
begin;
do $test$
declare supplier uuid:=gen_random_uuid(); relation_id uuid; application_id uuid:=gen_random_uuid(); qualification_id uuid:=gen_random_uuid(); offer_id uuid:=gen_random_uuid(); application_stamp timestamptz; reader_id uuid:=gen_random_uuid(); other_id uuid:=gen_random_uuid(); maker uuid:=gen_random_uuid(); reviewer uuid:=gen_random_uuid(); vol uuid:=gen_random_uuid(); ed uuid:=gen_random_uuid(); ord uuid:=gen_random_uuid(); pending_order uuid:=gen_random_uuid(); missing_payment uuid; req uuid; proposal uuid:=gen_random_uuid(); receipt uuid:=gen_random_uuid(); k text:='demo-manga-'||gen_random_uuid()::text; t timestamptz:=now()-interval '1 hour'; confirmed timestamptz; result jsonb;
begin
 if current_setting('loxada.demo.persist',true)='on' then
  select id into strict reader_id from auth.users where email='demo-manga-customer@example.invalid' and email_confirmed_at is not null and raw_app_meta_data->>'loxada_demo'='true';
 else
  insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data) values(reader_id,k||'customer@example.invalid',now(),'{}','{}');
 end if;
 if current_setting('loxada.demo.persist',true)='on' then
  select id into strict maker from auth.users where email='demo-manga-admin@example.invalid' and email_confirmed_at is not null and raw_app_meta_data->>'loxada_demo'='true';
 else
  insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data) values(maker,k||'admin@example.invalid',now(),'{}','{}');
 end if;
 if current_setting('loxada.demo.persist',true)='on' then
  select id into strict reviewer from auth.users where email='demo-manga-finance@example.invalid' and email_confirmed_at is not null and raw_app_meta_data->>'loxada_demo'='true';
 else
  insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data) values(reviewer,k||'finance@example.invalid',now(),'{}','{}');
 end if;
 if current_setting('loxada.demo.persist',true)='on' then
  select id into strict supplier from auth.users where email='demo-manga-supplier@example.invalid' and email_confirmed_at is not null and raw_app_meta_data->>'loxada_demo'='true';
 else
  insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data) values(supplier,k||'supplier@example.invalid',now(),'{}','{}');
 end if;
 if current_setting('loxada.demo.persist',true)='on' then
  select id into strict other_id from auth.users where email='demo-manga-second-reader@example.invalid' and email_confirmed_at is not null and raw_app_meta_data->>'loxada_demo'='true';
 else
  insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data) values(other_id,k||'second-reader@example.invalid',now(),'{}','{}');
 end if;
 insert into public.portal_accounts(user_id,account_type,display_name,status) values(reader_id,'reader','[DEMO] Harbor participant','active'),(other_id,'reader','[DEMO] Harbor participant','active') on conflict(user_id) do update set account_type='reader',status='active';
 insert into public.staff_roles(user_id,role) values(maker,'dept_admin'),(reviewer,'dept_admin');
 insert into manga_analytics.dim_work(work_id,title,content_kind) values(k,'[DEMO] Harbor Tales — Volume 1','MANGA');
 insert into book_sales.volumes(volume_id,work_id,volume_number,title) values(vol,k,1,'[DEMO] Harbor Tales — Volume 1');
 insert into book_sales.editions(edition_id,volume_id,format,offer_revision,supplier_key,item_net,unit_tax,shipping,terms_ref,rights_ref,holder_bps,sale_from,sale_until,continued_access) values(ed,vol,'digital',1,supplier::text,1000,0,0,k,k,8000,t,now()+interval '1 day',true);
 insert into book_sales.orders(order_id,reader_id,edition_id,offer_revision,qty,item_net,unit_tax,shipping,holder_bps,terms_ref,rights_ref,supplier_key,status,created_at,expires_at,unlocked_at) values(ord,reader_id,ed,1,1,1000,0,0,8000,k,k,supplier::text,'unlocked',t,t+interval '15 minutes',t);
 insert into book_sales.payments(provider,charge,order_id,amount,currency,confirmed_at,evidence,outcome) values('rollback',k,ord,1000,'PHP',t,k,'fulfilled'),('rollback',k||'extra',ord,1000,'PHP',t+interval '1 minute',k,'refund_due');
 insert into book_sales.orders(order_id,reader_id,edition_id,offer_revision,qty,item_net,unit_tax,shipping,holder_bps,terms_ref,rights_ref,supplier_key,status,created_at,expires_at) values(pending_order,reader_id,ed,1,1,1000,0,0,8000,k,k,supplier::text,'pending',now(),now()+interval '15 minutes');
 perform set_config('request.jwt.claim.sub',reader_id::text,true);
 begin perform public.manga_bi_finance_cube();raise exception 'CUBE TEST FAIL customer access';exception when insufficient_privilege then null;end;
 missing_payment:=public.book_request_support(pending_order,'payment','Payment has not appeared');
 if missing_payment is null or exists(select 1 from book_sales.payments where order_id=pending_order) or (select unlocked_at from book_sales.orders where order_id=pending_order) is not null then raise exception 'Missing payment request granted access';end if;
 req:=public.book_request_support(ord,'digital_access','Page unavailable');
 if public.book_request_support(ord,'digital_access','Page unavailable')<>req then raise exception 'Request replay duplicated';end if;
 begin perform public.book_close_support(req,'reader_confirmed');raise exception 'TEST FAIL premature closure';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 result:=public.book_my_support(ord,1);
 if result->'order'->>'title'<>'[DEMO] Harbor Tales — Volume 1' or not exists(select 1 from jsonb_array_elements(result->'rows') x where x->>'id'=req::text and x->>'catalog_ready'='false') then raise exception 'Own support record missing %',result;end if;
 begin perform public.book_support_workspace('open',1);raise exception 'TEST FAIL staff queue';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub',other_id::text,true);
 result:=public.book_my_support(null,1);
 if exists(select 1 from jsonb_array_elements(result->'rows') x where x->>'id'=req::text) then raise exception 'Cross reader disclosure';end if;
 begin perform public.book_request_support(ord,'payment','Other order');raise exception 'TEST FAIL other order';exception when no_data_found then null;end;
 begin perform public.book_close_support(req,'withdrawn');raise exception 'TEST FAIL other close';exception when no_data_found then null;end;
 perform set_config('request.jwt.claim.sub',maker::text,true);
 result:=public.book_support_workspace('open',1);
 if not exists(select 1 from jsonb_array_elements(result->'rows') x where x->>'id'=req::text) then raise exception 'Staff queue missing request';end if;
 perform public.book_reply_support(req,'Please retry the purchased edition.');
 begin perform public.book_propose_duplicate_refund(proposal,ord,'rollback',k||'extra','test');raise exception 'TEST FAIL missing delegation';exception when insufficient_privilege then null;end;
 insert into commercial_work.delegation(user_id,scope,authority_ref,valid_from,valid_until) values(maker,'payment','rollback',now()-interval '1 day',now()+interval '1 day'),(maker,'finance','rollback',now()-interval '1 day',now()+interval '1 day'),(reviewer,'finance','rollback',now()-interval '1 day',now()+interval '1 day');
 begin perform book_sales.confirm_refund(receipt,ord,'rollback',k||'extra',k||'refund',clock_timestamp(),1000,'test');raise exception 'TEST FAIL bypass';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 perform public.book_propose_duplicate_refund(proposal,ord,'rollback',k||'extra','duplicate evidence');
 begin perform public.book_review_duplicate_refund(proposal,true,'self review');raise exception 'TEST FAIL self-review';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 perform set_config('request.jwt.claim.sub',reviewer::text,true);
 result:=public.book_support_workspace('payments',1);
 if not exists(select 1 from jsonb_array_elements(result->'rows') x where x->>'proposal_id'=proposal::text and x->>'routine_status'='pending' and x->>'can_review'='true') then raise exception 'Pending review missing';end if;
 perform public.book_review_duplicate_refund(proposal,true,'independent evidence');
 begin perform book_sales.confirm_refund(receipt,ord,'rollback',k||'extra',k||'refund',clock_timestamp(),999,'test');raise exception 'TEST FAIL incorrect amount';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 confirmed:=clock_timestamp();
 if not book_sales.confirm_refund(receipt,ord,'rollback',k||'extra',k||'refund',confirmed,1000,'test confirmed evidence') then raise exception 'Refund confirmation failed';end if;
 if not book_sales.confirm_refund(receipt,ord,'rollback',k||'extra',k||'refund',confirmed,1000,'test confirmed evidence') then raise exception 'Replay failed';end if;
 if (select count(*) from book_sales.refunds where order_id=ord)<>1 or not exists(select 1 from book_sales.duplicate_refund_receipt where proposal_id=proposal and refund_id=receipt) then raise exception 'Receipt not linked exactly';end if;
 if (select access_revoked_at from book_sales.orders where order_id=ord) is not null or (select status from book_sales.orders where order_id=ord)<>'unlocked' or exists(select 1 from book_sales.sale_credits where order_id=ord) then raise exception 'Duplicate refund changed entitlement or earned sale';end if;
 result:=public.book_support_workspace('payments',1);
 if not exists(select 1 from jsonb_array_elements(result->'rows') x where x->>'proposal_id'=proposal::text and x->>'routine_status'='confirmed' and x->>'refunded'='1000') then raise exception 'Confirmed status missing';end if;
 perform set_config('request.jwt.claim.sub',reader_id::text,true);
 result:=public.book_my_support(ord,1);
 if not exists(select 1 from jsonb_array_elements(result->'rows') x where x->>'id'=req::text and x->'replies'->0->>'message'='Please retry the purchased edition.') then raise exception 'Reply not visible';end if;
 perform public.book_close_support(req,'reader_confirmed');
 if not exists(select 1 from book_sales.support_request where id=req and closure='reader_confirmed') then raise exception 'Reader closure missing';end if;
 result:=public.book_orders(reader_id,1);
 if not exists(select 1 from jsonb_array_elements(result) x where x->>'order_id'=ord::text and x->>'refunded_centavos'='1000' and x->>'status'='unlocked') then raise exception 'Customer receipt incorrect';end if;
 insert into public.portal_accounts(user_id,account_type,display_name,status) values(supplier,'creator','[DEMO] Harbor Creative Studio','active') on conflict(user_id) do update set account_type='creator',status='active',display_name=excluded.display_name;
 insert into public.supplier_relationships(user_id,supplier_type,invited_email,invited_by,status,accepted_at,completed_at) values(supplier,'creator',(select email from auth.users where id=supplier),maker,'completed',now()-interval '2 days',now()-interval '1 day') returning id into relation_id;
 insert into public.supplier_applications(id,user_id,legal_name,contact_email,capability_statement,affirmed,status,reviewed_at) values(application_id,supplier,'[DEMO] Harbor Creative Studio',(select email from auth.users where id=supplier),'Synthetic sample rights and deliverables for Harbor Tales',true,'verified',now()) returning updated_at into application_stamp;
 insert into supply_work.qualifications(id,application_id,owner_id,supplier_role,application_revision,reviewer_id,evidence_ref,assessment) values(qualification_id,application_id,supplier,'creator',application_stamp,reviewer,k,'Demo qualification only');
 insert into supply_work.items(id,owner_id,application_id,supplier_role,head,external_key) values(offer_id,supplier,application_id,'creator',1,k);
 insert into supply_work.revisions(item_id,revision,state,title,fields,application_revision,qualification_id) values(offer_id,1,'submitted','[DEMO] Harbor Tales — Volume 1',jsonb_build_object('namespace',k,'external_id','harbor-tales','season','1','episodes','1','language','English','territories','PH','platform','Web','valid_from',(now()::date-1)::text,'valid_until',(now()::date+90)::text,'price_centavos',1000,'manifest','demo material','authority_claim','DEMO ONLY'),application_stamp,qualification_id);
 insert into public.supplier_messages(relationship_id,sender_user_id,sender_kind,body,created_at) values
 (relation_id,maker,'admin','[DEMO] Thank you for your interest in the Harbor Tales collection. Please send the manuscript and publication terms.',clock_timestamp()-interval '3 minutes'),
 (relation_id,supplier,'supplier','[DEMO] I have submitted the title submission. Could you confirm the requirements before we proceed?',clock_timestamp()-interval '2 minutes'),
 (relation_id,maker,'admin','[DEMO] Received. We will review the submitted evidence and confirm the next step.',clock_timestamp()-interval '1 minute');
 if (select count(*) from public.supplier_messages where relationship_id=relation_id)<>3 then raise exception 'Demo thread is not linked';end if;
 if not exists(select 1 from public.supplier_relationships where id=relation_id and user_id=supplier and last_sender_kind='admin' and last_message_at is not null) then raise exception 'Demo inbox metadata missing';end if;
 -- History uses actual source records; no precomputed dashboard values.
 declare base_month date:=(date_trunc('month',now() at time zone 'Asia/Manila')::date-interval '6 months')::date; month_key date; closed_day date; start_at timestamptz; until_at timestamptz; previous_end timestamptz[]:=array_fill(null::timestamptz,array[15]); people uuid[]:=array[]::uuid[]; person uuid; j integer; i integer; ref text; packet jsonb; hist_order uuid; hist_quote uuid; hist_line uuid; hist_alloc uuid; hist_period uuid; hist_vol uuid; hist_edition uuid; 
 begin
 for j in 1..15 loop
  person:=gen_random_uuid();
  if current_setting('loxada.demo.persist',true)='on' then
   select id into strict person from auth.users where email='demo-manga-history-'||lpad(j::text,2,'0')||'@example.invalid' and email_confirmed_at is not null and raw_app_meta_data->>'loxada_demo'='true';
  else
   insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data) values(person,k||'-history-'||j||'@example.invalid',now(),'{}','{}');
  end if;
  insert into public.portal_accounts(user_id,account_type,display_name,status) values(person,'reader','[DEMO] Harbor customer '||lpad(j::text,2,'0'),'active') on conflict(user_id) do update set account_type='reader',display_name=excluded.display_name,status='active';
  people:=array_append(people,person);
 end loop;
 for i in 0..5 loop
  month_key:=(base_month+make_interval(months=>i))::date;
  start_at:=(month_key+interval '1 day') at time zone 'Asia/Manila';
  hist_vol:=gen_random_uuid();hist_edition:=gen_random_uuid();
  insert into book_sales.volumes(volume_id,work_id,volume_number,title) values(hist_vol,k,i+2,'[DEMO] Harbor Tales — Volume '||(i+2));
  insert into book_sales.editions(edition_id,volume_id,format,offer_revision,supplier_key,item_net,unit_tax,shipping,terms_ref,rights_ref,holder_bps,sale_from,sale_until,continued_access) values(hist_edition,hist_vol,'digital',1,supplier::text,1000,0,0,k,k,8000,start_at-interval '1 day',now()+interval '90 days',true);
  for j in 1..10+i loop
   person:=people[j];ref:=k||'-history-'||i||'-'||j;hist_order:=gen_random_uuid();
   insert into book_sales.orders(order_id,reader_id,edition_id,offer_revision,qty,item_net,unit_tax,shipping,holder_bps,terms_ref,rights_ref,supplier_key,status,created_at,expires_at,unlocked_at) values(hist_order,person,hist_edition,1,1,1000,0,0,8000,k,k,supplier::text,'unlocked',start_at,start_at+interval '15 minutes',start_at+interval '1 minute');
   insert into book_sales.payments(provider,charge,order_id,amount,currency,confirmed_at,evidence,outcome) values('demo',ref,hist_order,1000,'PHP',start_at+interval '1 minute',ref,'fulfilled');
  end loop;
  for closed_day in select x::date from generate_series(month_key::timestamp,(month_key+interval '1 month'-interval '1 day')::timestamp,interval '1 day') x loop
   perform manga_analytics.close_commercial_day(closed_day,manga_analytics.commercial_digest(closed_day),'DEMO reconciliation: '||k);
  end loop;
  packet:=department_transport.finance_month_candidate(month_key,1,statement_timestamp());
  if packet is null or packet->>'coverage'<>'released' then raise exception 'Demo month % did not release: %',month_key,packet;end if;
  if not exists(select 1 from jsonb_array_elements(packet->'rows') x where x->>'volume_id'=hist_vol::text and (x->>'units_delivered')::integer=10+i and (x->>'earned_sales_centavos')::bigint=(10+i)*1000) then raise exception 'Book source reconciliation mismatch %',packet;end if;
 end loop;
 end;
 declare m date:=(date_trunc('month',now() at time zone 'Asia/Manila')-interval '6 months')::date; packet jsonb; digest text; cutoff timestamptz:=statement_timestamp(); v jsonb;
 begin
 perform set_config('request.jwt.claim.sub',reader_id::text,true);
 begin perform public.manga_bi_closed_months();raise exception 'BI TEST FAIL customer access';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub',maker::text,true);
 v:=public.manga_bi_closed_months();
 if jsonb_array_length(v)<>6 or v->0->>'status'<>'not_approved' or v->0->>'value' is not null then raise exception 'Missing approval not distinguished %',v;end if;
 packet:=department_transport.finance_month_candidate(m,1,cutoff);
 digest:=encode(sha256(convert_to(packet::text,'UTF8')),'hex');
 insert into department_transport.finance_release(month,revision,through_time,digest,reconciliation_ref,disclosure_ref,approved_from,expires_at,approved_by) values(m,1,cutoff,digest,'rollback only','rollback only',now()-interval '1 minute',now()+interval '1 day',maker);
 v:=public.manga_bi_finance_cube();
 if v->0->>'status'<>'released' or v->0->'rows'->0->>'units_delivered'<>'10' or jsonb_typeof(v->0->'rows'->0->'units_delivered')<>'string' then raise exception 'Cube exact row mismatch %',v;end if;
 v:=public.manga_bi_closed_months();
 if v->0->>'status'<>'verified' or v->0->>'value'<>'10' then raise exception 'Approved exact source total mismatch %',v;end if;
 update department_transport.finance_release set expires_at=now()-interval '1 second' where month=m and revision=1;
 v:=public.manga_bi_closed_months();
 if v->0->>'status'<>'expired' or v->0->>'value' is not null then raise exception 'Expired value leaked';end if;
 update department_transport.finance_release set expires_at=now()+interval '1 day',digest=repeat('0',64) where month=m and revision=1;
 v:=public.manga_bi_closed_months();
 if v->0->>'status'<>'source_changed' or v->0->>'value' is not null then raise exception 'Changed source value leaked';end if;
 update department_transport.finance_release set revoked_at=now(),withdrawn_by=maker where month=m and revision=1;
 v:=public.manga_bi_finance_cube();
 if v->0->>'status'<>'withdrawn' or v->0->'rows'<>'[]'::jsonb then raise exception 'Withdrawn cube facts leaked';end if;
 v:=public.manga_bi_closed_months();
 if v->0->>'status'<>'withdrawn' or v->0->>'value' is not null then raise exception 'Withdrawn value leaked';end if;
 end;
end $test$;
rollback;