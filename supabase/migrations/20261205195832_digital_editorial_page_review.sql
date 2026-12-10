create function public.book_review_chapter_page(p_item uuid,p_revision integer,p_delivery uuid,p_page integer,p_manifest text)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid; plan book_sales.digital_delivery_plan; approval book_sales.release_approvals; manifest jsonb; page record;
begin
 actor:=commercial_work.admin();
 if p_item is null or p_revision is null or p_revision<1 or p_delivery is null or p_page is null or p_page<1 or p_page>1000
 or p_manifest is null or p_manifest !~ '^[a-f0-9]{64}$' then return null;end if;
 select * into plan from book_sales.digital_delivery_plan where item_id=p_item and revision=p_revision;
 if not found or plan.revoked_at is not null or plan.expires_at<=now()
 or book_sales.digital_source_fingerprint(p_item,p_revision) is distinct from plan.source_fingerprint then return null;end if;
 if plan.approval_id is not null then
  select * into approval from book_sales.release_approvals where id=plan.approval_id;
  if not found or approval.revoked_at is not null or approval.edition_id is not null or least(approval.approved_until,approval.sale_until)<=now()
   or not coalesce(commercial_work.allowed(plan.reviewed_by,'rights'),false)
   or not coalesce(commercial_work.allowed(plan.reviewed_by,'finance'),false) then return null;end if;
 end if;
 if not (coalesce(commercial_work.allowed(actor,'rights'),false) and coalesce(commercial_work.allowed(actor,'finance'),false))
 and not coalesce(approval.publisher_id=actor,false) then raise insufficient_privilege;end if;
 manifest:=book_sales.digital_manifest(p_item,p_revision);
 if jsonb_array_length(manifest)=0 or exists(select 1 from jsonb_array_elements(manifest) x where x->>'valid' is distinct from 'true')
 or p_manifest is distinct from encode(sha256(convert_to(manifest::text,'UTF8')),'hex') then return null;end if;
 select v.title,v.fields->>'content_kind' as kind,r.unit_position,d.page_count,a.body,a.image_key,a.checksum into page
 from supply_work.chapter_deliveries d join supply_work.revisions v on v.item_id=d.item_id and v.revision=d.revision
 join manga_analytics.dim_reading_unit_release r on r.release_version_id=d.release_version_id and r.edition_id=plan.dimension_edition
 join supply_work.chapter_assets a on a.delivery_id=d.id and a.page_no=p_page
 where d.id=p_delivery and d.item_id=p_item and d.revision=p_revision and d.revoked_at is null and d.listing_id is null and d.expires_at>now()
 and p_page<=d.page_count;
 if not found or page.checksum is null or page.checksum !~ '^[a-f0-9]{64}$' then return null;end if;
 if page.kind='LIGHT_NOVEL' then
  if page.body is null or length(page.body) not between 1 and 50000 or page.image_key is not null or page.checksum<>encode(sha256(convert_to(page.body,'UTF8')),'hex') then return null;end if;
 elsif page.kind='MANGA' then
  if page.body is not null or page.image_key is null or page.image_key !~ ('^'||p_delivery||'/[a-f0-9-]{36}\.webp$') then return null;end if;
 else return null;end if;
 return jsonb_build_object('title',page.title,'kind',page.kind,'chapter',page.unit_position,'pages',page.page_count,'page',p_page,'body',page.body,'image_key',page.image_key,'checksum',page.checksum,'manifest',p_manifest);
end $$;
revoke all on function public.book_review_chapter_page(uuid,integer,uuid,integer,text) from public,anon,authenticated,service_role;
grant execute on function public.book_review_chapter_page(uuid,integer,uuid,integer,text) to authenticated;
