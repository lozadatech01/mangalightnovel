begin;
do $test$
declare reader_id uuid:=gen_random_uuid(); other_id uuid:=gen_random_uuid(); maker uuid:=gen_random_uuid(); reviewer uuid:=gen_random_uuid(); vol uuid:=gen_random_uuid(); ed uuid:=gen_random_uuid(); ord uuid:=gen_random_uuid(); pending_order uuid:=gen_random_uuid(); missing_payment uuid; req uuid; proposal uuid:=gen_random_uuid(); receipt uuid:=gen_random_uuid(); k text:='rollback-'||gen_random_uuid()::text; t timestamptz:=now()-interval '1 hour'; confirmed timestamptz; result jsonb; key_value text; digest_value text; assessment uuid; initial_count bigint; 
begin
 insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data) values(reader_id,k||'r@example.invalid',now(),'{}','{}'),(other_id,k||'o@example.invalid',now(),'{}','{}'),(maker,k||'m@example.invalid',now(),'{}','{}'),(reviewer,k||'f@example.invalid',now(),'{}','{}');
 insert into public.portal_accounts(user_id,account_type,display_name,status) values(reader_id,'reader','Rollback reader','active'),(other_id,'reader','Rollback other','active') on conflict(user_id) do update set account_type='reader',status='active';
 insert into public.staff_roles(user_id,role) values(maker,'dept_admin'),(reviewer,'dept_admin');
 insert into manga_analytics.dim_work(work_id,title,content_kind) values(k,'Rollback title','MANGA');
 insert into book_sales.volumes(volume_id,work_id,volume_number,title) values(vol,k,1,'Rollback volume');
 insert into book_sales.editions(edition_id,volume_id,format,offer_revision,supplier_key,item_net,unit_tax,shipping,terms_ref,rights_ref,holder_bps,sale_from,sale_until,continued_access) values(ed,vol,'digital',1,k,1000,0,0,k,k,8000,t,now()+interval '1 day',true);
 insert into book_sales.orders(order_id,reader_id,edition_id,offer_revision,qty,item_net,unit_tax,shipping,holder_bps,terms_ref,rights_ref,supplier_key,status,created_at,expires_at,unlocked_at) values(ord,reader_id,ed,1,1,1000,0,0,8000,k,k,k,'unlocked',t,t+interval '15 minutes',t);
 insert into book_sales.payments(provider,charge,order_id,amount,currency,confirmed_at,evidence,outcome) values('rollback',k,ord,1000,'PHP',t,k,'fulfilled'),('rollback',k||'extra',ord,1000,'PHP',t+interval '1 minute',k,'refund_due');
 insert into book_sales.orders(order_id,reader_id,edition_id,offer_revision,qty,item_net,unit_tax,shipping,holder_bps,terms_ref,rights_ref,supplier_key,status,created_at,expires_at) values(pending_order,reader_id,ed,1,1,1000,0,0,8000,k,k,k,'pending',now(),now()+interval '15 minutes');
 insert into book_sales.payments(provider,charge,order_id,amount,currency,confirmed_at,evidence,outcome) values('rollback',k||'mismatch',pending_order,500,'PHP',t,k,'mismatch');
 insert into commercial_work.delegation(user_id,scope,authority_ref,valid_from,valid_until) values(maker,'payment',k,t,now()+interval '1 day'),(maker,'finance',k,t,now()+interval '1 day'),(reviewer,'finance',k,t,now()+interval '1 day');
 key_value:=jsonb_build_array('rollback',k||'mismatch')::text;

 perform set_config('request.jwt.claim.sub',reader_id::text,true);
 begin perform public.commercial_refund_exception_workspace('open',1);raise exception 'TEST FAIL buyer queue';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub',maker::text,true);
 select commercial_work.refund_exception_digest(snapshot) into strict digest_value from commercial_work.refund_exception_source where source_key=key_value;
 result:=public.commercial_refund_exception_workspace('open',1);
 if not exists(select 1 from jsonb_array_elements(result->'rows') x where x->>'key'=key_value and x->>'status'='unassessed' and x->>'can_assess'='true') then raise exception 'Exception queue missing %',result;end if;
 begin perform public.commercial_assess_refund_exception(key_value,'wrong','reconcile',k);raise exception 'TEST FAIL stale digest';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 begin perform public.commercial_assess_refund_exception(key_value,digest_value,'owner_review',k);raise exception 'TEST FAIL uncertainty bypass';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 assessment:=public.commercial_assess_refund_exception(key_value,digest_value,'reconcile',k);
 begin perform public.commercial_review_refund_exception(assessment,true,k);raise exception 'TEST FAIL self review';exception when others then if sqlerrm like 'TEST FAIL%' then raise;end if;end;
 perform set_config('request.jwt.claim.sub',reviewer::text,true);
 perform public.commercial_review_refund_exception(assessment,true,k);
 result:=public.commercial_refund_exception_workspace('open',1);
 if not exists(select 1 from jsonb_array_elements(result->'rows') x where x->>'assessment_id'=assessment::text and x->>'status'='reconciliation_required') then raise exception 'Assessment history missing %',result;end if;
 if exists(select 1 from book_sales.refunds where order_id=pending_order) then raise exception 'Assessment created refund';end if;
 update commercial_work.delegation set valid_until=now()-interval '1 minute' where user_id=reviewer and scope='finance';
 result:=public.commercial_refund_exception_workspace('open',1);
 if not exists(select 1 from jsonb_array_elements(result->'rows') x where x->>'assessment_id'=assessment::text and x->>'status'='authority_changed') then raise exception 'Expired review authority not reflected';end if;
 result:=public.commercial_refund_exception_workspace('history',1);
 if not exists(select 1 from jsonb_array_elements(result->'rows') x where x->>'assessment_id'=assessment::text and x->>'review_evidence'=k) then raise exception 'Review evidence absent';end if;
end $test$;
rollback;