-- ISOLATED DISPOSABLE DATABASE ONLY. After all migrations, never against school/production.
-- Synthetic transaction, no provider, storage or external payment calls.
-- Run in autocommit as one statement; the nested subtransaction always rolls back.
-- statement_timestamp and transaction_timestamp must agree for exact payment evidence.
do $test$
declare supplier uuid:=gen_random_uuid(); reader uuid:=gen_random_uuid(); outsider uuid:=gen_random_uuid(); reviewer uuid:=gen_random_uuid(); editor uuid:=gen_random_uuid();
 app uuid:=gen_random_uuid(); item uuid:=gen_random_uuid(); stamp timestamptz; k text:='fixture-'||gen_random_uuid();
 m jsonb; d1 uuid; d2 uuid; approval uuid; ed uuid; ord uuid:=gen_random_uuid(); listing uuid; release_key text; attempt uuid:=gen_random_uuid(); charge_at timestamptz:=now(); fixture_body text:='Synthetic light novel fixture';
begin
 if transaction_timestamp() is distinct from statement_timestamp() then raise exception 'Run this fixture as a single autocommit statement';end if;
 begin
 insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data)
 values(supplier,k||'s@example.invalid',now(),'{}','{}'),(reader,k||'r@example.invalid',now(),'{}','{}'),(outsider,k||'o@example.invalid',now(),'{}','{}'),
 (reviewer,k||'v@example.invalid',now(),'{}','{}'),(editor,k||'e@example.invalid',now(),'{}','{}');
 insert into public.portal_accounts(user_id,account_type,display_name,status) values(supplier,'creator','Fixture author','active'),(reader,'reader','Fixture reader','active'),(outsider,'reader','Other reader','active') on conflict(user_id) do update set account_type=excluded.account_type,status='active';
 insert into public.staff_roles(user_id,role) values(reviewer,'dept_admin'),(editor,'dept_admin');
 insert into public.supplier_applications(id,user_id,legal_name,contact_email,capability_statement,affirmed,status,reviewed_at)
 values(app,supplier,'Fixture author',k||'s@example.invalid','Synthetic isolated fixture',true,'verified',now()) returning updated_at into stamp;
 insert into supply_work.items(id,owner_id,application_id,supplier_role,head) values(item,supplier,app,'creator',1);
 insert into supply_work.revisions(item_id,revision,state,title,fields,application_revision,qualification_id)
 values(item,1,'submitted',k,jsonb_build_object('content_kind','LIGHT_NOVEL','language','en','format','text','requested_scope',jsonb_build_object('channel','web','territory','WORLD')),stamp,null);
 if commercial_work.qualified_title(item,1) is distinct from true then raise exception 'Verified author cannot reach print procurement';end if;
 insert into commercial_work.delegation(user_id,scope,authority_ref,valid_from,valid_until)
 values(reviewer,'rights','fixture',now()-interval '1 day',now()+interval '15 days'),(reviewer,'finance','fixture',now()-interval '1 day',now()+interval '15 days');
 perform set_config('request.jwt.claim.sub',supplier::text,true);
 begin perform public.book_open_digital_delivery(item,1,1,'',array[1,1],'fixture',now()+interval '7 days');raise exception 'TEST FAIL supplier self-open';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub',reviewer::text,true);
 perform public.book_open_digital_delivery(item,1,1,'',array[1,1],'fixture permission',now()+interval '7 days');
 perform set_config('request.jwt.claim.sub',supplier::text,true);
 if public.book_supplier_digital_status(item,1)->>'state' is distinct from 'awaiting_pages' then raise exception 'Supplier delivery status missing';end if;
 perform set_config('request.jwt.claim.sub',outsider::text,true);
 if public.book_supplier_digital_status(item,1) is not null then raise exception 'Cross-supplier status leakage';end if;
 perform set_config('request.jwt.claim.sub',reviewer::text,true);
 m:=public.book_digital_workflow(item,1);
 if m->>'ready' is distinct from 'false' or jsonb_array_length(m->'chapters')<>2 then raise exception 'Empty delivery marked complete';end if;
 d1:=(m->'chapters'->0->>'id')::uuid;d2:=(m->'chapters'->1->>'id')::uuid;
 if public.supplier_stage_page(outsider,item,d1,1,fixture_body,null,encode(sha256(convert_to(fixture_body,'UTF8')),'hex')) then raise exception 'Wrong owner can upload';end if;
 if public.supplier_stage_page(supplier,item,d1,1,fixture_body,null,encode(sha256(convert_to(fixture_body,'UTF8')),'hex')) is distinct from true then raise exception 'First chapter failed';end if;
 m:=public.book_digital_workflow(item,1);
 begin perform public.book_review_digital_delivery(item,1,editor,m->>'manifest_digest',1000,100,k,k,k,k,k,now()-interval '1 hour',now()+interval '3 days');raise exception 'TEST FAIL incomplete manifest approved';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 if public.supplier_stage_page(supplier,item,d2,1,fixture_body,null,encode(sha256(convert_to(fixture_body,'UTF8')),'hex')) is distinct from true then raise exception 'Second chapter failed';end if;
 m:=public.book_digital_workflow(item,1);
 if m->>'can_review' is distinct from 'true' then raise exception 'Complete delivery not reviewable';end if;
 begin perform public.book_review_digital_delivery(item,1,reviewer,m->>'manifest_digest',1000,100,k,k,k,k,k,now()-interval '1 hour',now()+interval '3 days');raise exception 'TEST FAIL self publication';exception when insufficient_privilege then null;end;
 begin perform public.book_review_digital_delivery(item,1,editor,repeat('0',64),1000,100,k,k,k,k,k,now()-interval '1 hour',now()+interval '3 days');raise exception 'TEST FAIL stale manifest';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 approval:=public.book_review_digital_delivery(item,1,editor,m->>'manifest_digest',1000,100,k,k,k,k,k,now()-interval '1 hour',now()+interval '3 days');
 if exists(select 1 from book_sales.editions where supplier_key=supplier::text) then raise exception 'Approval prematurely published';end if;
 begin
 update commercial_work.delegation set revoked_at=now() where user_id=reviewer and scope='finance';
 perform public.book_publish_approved_digital(editor,approval);
 raise exception 'TEST FAIL revoked reviewer published';
 exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 ed:=public.book_publish_approved_digital(editor,approval);
 if public.book_publish_approved_digital(editor,approval) is distinct from ed or (select count(*) from book_sales.edition_chapters where edition_id=ed)<>2 then raise exception 'Publication replay or chapter binding failed';end if;
 perform set_config('request.jwt.claim.sub',supplier::text,true);
 if public.book_supplier_digital_status(item,1)->>'state' is distinct from 'published' then raise exception 'Supplier publication status missing';end if;
 select listing_id into strict listing from book_sales.edition_chapters where edition_id=ed and position=1;
 select source_key into strict release_key from customer_catalog.listings where id=listing;
 if exists(select 1 from public.reader_page(reader,listing,1)) then raise exception 'Unpaid access';end if;
 m:=public.book_begin_checkout(reader,ord,ed,1,1,null);
 if m->>'amount_centavos' is distinct from '1100' then raise exception 'Checkout terms mismatch';end if;
 if public.book_confirm_payment('rollback-fixture',k,ord,1100,'PHP',charge_at,k) is distinct from 'fulfilled' then raise exception 'Exact payment failed';end if;
 if public.book_confirm_payment('rollback-fixture',k,ord,1100,'PHP',charge_at,k) is distinct from 'duplicate' then raise exception 'Payment replay failed';end if;
 if not exists(select 1 from public.reader_page(reader,listing,1) rp where rp.body='Synthetic light novel fixture') then raise exception 'Paid reader access missing';end if;
 if exists(select 1 from public.reader_page(outsider,listing,1)) or public.book_begin_checkout(reader,gen_random_uuid(),ed,1,1,null) is not null then raise exception 'Ownership or duplicate-purchase gate failed';end if;
 if public.reader_ack(reader,listing,attempt,1,release_key,true) is distinct from true then raise exception 'Reading event not recorded';end if;
 if not exists(select 1 from customer_catalog.reading_attempts where attempt_id=attempt and completed_at is not null) then raise exception 'Reading completion missing';end if;
 if not exists(select 1 from book_sales.digital_supplier_statement where supplier_key=supplier::text and earned_centavos=1000 and rights_holder_centavos=800 and loxada_before_provider_fees_centavos=200) then raise exception 'Original 80/20 royalty wrong';end if;
 if has_function_privilege('anon','public.book_open_digital_delivery(uuid,integer,integer,text,integer[],text,timestamp with time zone)','EXECUTE') or has_function_privilege('authenticated','public.supplier_chapter_deliveries(uuid,uuid)','EXECUTE') then raise exception 'Unauthorized grant';end if;
 raise exception using errcode='ZL001',message='Successful synthetic fixture rollback';
 exception when sqlstate 'ZL001' then
  raise notice 'PASS: all assertions reached; synthetic fixture rolled back';
 end;
end $test$;
