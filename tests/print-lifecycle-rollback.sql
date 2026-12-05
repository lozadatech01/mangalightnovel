-- ISOLATED DISPOSABLE DATABASE ONLY. Rollback fixture, no external provider or carrier calls.
-- Run in autocommit as one statement; the nested subtransaction always rolls back.
-- statement_timestamp and transaction_timestamp must agree for exact payment evidence.
do $test$
declare supplier uuid:=gen_random_uuid(); buyer uuid:=gen_random_uuid(); other_buyer uuid:=gen_random_uuid(); maker uuid:=gen_random_uuid(); reviewer uuid:=gen_random_uuid();
 app uuid:=gen_random_uuid(); item uuid:=gen_random_uuid(); budget uuid:=gen_random_uuid(); req uuid:=gen_random_uuid(); delivery uuid:=gen_random_uuid();
 ord uuid:=gen_random_uuid(); shipment uuid:=gen_random_uuid(); ed uuid; lot uuid; stamp timestamptz; t timestamptz:=now(); k text:='print-fixture-'||gen_random_uuid();
 quote jsonb; address jsonb:='{"first":"Fixture","last":"Buyer","line":"Synthetic address","city":"Iloilo","province":"Iloilo","postal":"5000","phone":"09123456789","country":"PH"}'::jsonb;
begin
 if transaction_timestamp() is distinct from statement_timestamp() then raise exception 'Run this fixture as a single autocommit statement';end if;
 begin
 insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data)
 values(supplier,k||'s@example.invalid',t,'{}','{}'),(buyer,k||'b@example.invalid',t,'{}','{}'),(other_buyer,k||'o@example.invalid',t,'{}','{}'),(maker,k||'m@example.invalid',t,'{}','{}'),(reviewer,k||'r@example.invalid',t,'{}','{}');
 insert into public.portal_accounts(user_id,account_type,display_name,status) values(supplier,'creator','Fixture author','active'),(buyer,'reader','Fixture buyer','active'),(other_buyer,'reader','Fixture other','active') on conflict(user_id) do update set account_type=excluded.account_type,status='active';
 insert into public.staff_roles(user_id,role) values(maker,'dept_admin'),(reviewer,'dept_admin');
 insert into public.supplier_applications(id,user_id,legal_name,contact_email,capability_statement,affirmed,status,reviewed_at)
 values(app,supplier,'Fixture author',k||'s@example.invalid','Synthetic isolated fixture',true,'verified',t) returning updated_at into stamp;
 insert into supply_work.items(id,owner_id,application_id,supplier_role,head) values(item,supplier,app,'creator',1);
 insert into supply_work.revisions(item_id,revision,state,title,fields,application_revision,qualification_id)
 values(item,1,'submitted',k,jsonb_build_object('content_kind','MANGA','language','en','format','pages','requested_scope',jsonb_build_object('channel','web','territory','WORLD')),stamp,null);
 insert into commercial_work.delegation(user_id,scope,authority_ref,valid_from,valid_until)
 select reviewer,s,'fixture',t-interval '1 day',t+interval '15 days' from unnest(array['rights','finance','routine','acceptance','payment']) s;
 insert into commercial_work.delegation(user_id,scope,authority_ref,valid_from,valid_until)
 values(maker,'payment','fixture',t-interval '1 day',t+interval '15 days');
 insert into commercial_work.budget(id,related_ref,label,ceiling,owner_evidence,valid_until)
 values(budget,k,'Synthetic isolated budget',300000,'fixture only',t+interval '15 days');
 perform set_config('request.jwt.claim.sub',supplier::text,true);
 if not exists(select 1 from jsonb_array_elements(public.print_quote_workspace()) x where x->>'id'=item::text) then raise exception 'Verified author title cannot reach print quote workspace';end if;
 perform public.print_submit_quote(item,1,k,1,500,3,t+interval '10 days','fixture agreed wholesale terms');
 perform set_config('request.jwt.claim.sub',maker::text,true);
 perform public.commercial_create(req,item,1,'wholesale',budget,1500,3,false,'fixture three finished copies',t+interval '5 days');
 begin perform public.commercial_record_contract(req,k,k);raise exception 'TEST FAIL contract before review';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 perform set_config('request.jwt.claim.sub',reviewer::text,true);
 perform public.commercial_review(req,'rights','fixture verified print rights');
 perform public.commercial_review(req,'finance','fixture exact wholesale terms');
 perform public.commercial_review(req,'routine','fixture independent routine approval');
 perform set_config('request.jwt.claim.sub',maker::text,true);
 perform public.commercial_record_contract(req,k,'fixture notice');
 perform set_config('request.jwt.claim.sub',supplier::text,true);
 perform public.commercial_submit_delivery(delivery,req,k,3,'fixture delivery');
 perform set_config('request.jwt.claim.sub',reviewer::text,true);
 begin perform public.commercial_accept(delivery,3,1499,k,k);raise exception 'TEST FAIL mismatched landed cost';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 perform public.commercial_accept(delivery,3,1500,k,k);
 perform set_config('request.jwt.claim.sub',maker::text,true);
 perform public.print_prepare_release(req,'',true,1000,100,150,'fixture print rights','fixture retail terms','fixture-warehouse',t-interval '1 hour',t+interval '10 days');
 begin perform public.print_publish_receipt(delivery,k);raise exception 'TEST FAIL requester self-publication';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 perform set_config('request.jwt.claim.sub',reviewer::text,true);
 ed:=public.print_publish_receipt(delivery,'fixture independent stock release');
 select lot_id into strict lot from commercial_work.print_receipt where delivery_id=delivery and edition_id=ed;
 if not exists(select 1 from book_sales.available_stock where lot_id=lot and free=3 and cost_centavos=500) then raise exception 'Released stock cost or quantity mismatch';end if;
 perform public.commercial_record_execution(delivery,1500,k,'fixture external transfer evidence',t);
 perform set_config('request.jwt.claim.sub',maker::text,true);
 perform public.commercial_confirm_payment(delivery,1500,k,'fixture independent reconciliation',t);
 perform set_config('request.jwt.claim.sub',reviewer::text,true);
 perform public.commercial_complete(req,'fixture fully reconciled and accepted');
 if not exists(select 1 from commercial_work.completion where request_id=req and accepted_units=3 and reconciled_amount=1500) then raise exception 'Procurement completion missing';end if;
 quote:=public.book_begin_checkout(buyer,ord,ed,2,1,address);
 if quote->>'amount_centavos' is distinct from '2350' or not exists(select 1 from book_sales.available_stock where lot_id=lot and free=1) then raise exception 'Checkout price or stock reservation mismatch';end if;
 if public.book_confirm_payment('rollback-fixture',k,ord,2350,'PHP',t,k) is distinct from 'committed' then raise exception 'Exact customer charge failed';end if;
 if public.book_record_fulfillment(maker,shipment,ord,lot,2,t,'fixture dispatch','ship') is distinct from true then raise exception 'Dispatch failed';end if;
 if exists(select 1 from book_sales.earned_lines where order_id=ord) then raise exception 'Print sale earned before accepted delivery';end if;
 if public.book_record_fulfillment(maker,gen_random_uuid(),ord,shipment,2,t,'fixture delivery','deliver') is distinct from true then raise exception 'Delivery failed';end if;
 if not exists(select 1 from book_sales.earned_lines where order_id=ord and units=2 and item_net_centavos=2000 and cost_centavos=1000) then raise exception 'Earned sale or matched cost mismatch';end if;
 if not exists(select 1 from book_sales.available_stock where lot_id=lot and free=1) then raise exception 'Final stock mismatch';end if;
 if not exists(select 1 from jsonb_array_elements(public.book_orders(buyer,1)) x where x->>'order_id'=ord::text and x->>'status'='delivered') then raise exception 'Buyer receipt missing';end if;
 if exists(select 1 from jsonb_array_elements(public.book_orders(other_buyer,1)) x where x->>'order_id'=ord::text) then raise exception 'Cross-buyer receipt leaked';end if;
 raise exception using errcode='ZL001',message='Successful synthetic fixture rollback';
 exception when sqlstate 'ZL001' then
  raise notice 'PASS: all assertions reached; synthetic fixture rolled back';
 end;
end $test$;
