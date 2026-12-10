alter table supply_work.author_draft_page drop constraint author_draft_page_check;
alter table supply_work.author_draft_page add constraint author_draft_page_check check (
 (kind='MANGA' and body is null and image_key is not null and image_key ~ ('^author-drafts/'||item_id::text||'/[a-f0-9-]{36}[.]webp$')) or
 (kind='LIGHT_NOVEL' and image_key is null and body is not null and length(btrim(body)) between 1 and 50000 and checksum=encode(sha256(convert_to(body,'UTF8')),'hex'))
);
CREATE OR REPLACE FUNCTION public.author_draft_save(p_actor uuid, p_item uuid, p_head integer, p_volume integer, p_chapter integer, p_page integer, p_op text, p_body text, p_image text, p_checksum text, p_expected text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare k text; src supply_work.items; old supply_work.author_draft_page;
begin
 if p_op is null or p_op not in ('save','remove') or p_volume is null or p_chapter is null or p_page is null or p_volume not between 1 and 10000 or p_chapter not between 1 and 100 or p_page not between 1 and 1000 then return jsonb_build_object('result','invalid');end if;
 select * into src from supply_work.items where id=p_item and owner_id=p_actor for update;
 k:=supply_work.author_draft_kind(p_actor,p_item);
 if k is null or src.head is distinct from p_head or not exists(select 1 from supply_work.revisions where item_id=p_item and revision=src.head and state='draft') then return jsonb_build_object('result','locked');end if;
 select * into old from supply_work.author_draft_page where item_id=p_item and kind=k and volume_no=p_volume and chapter_no=p_chapter and page_no=p_page;
 if old.checksum is distinct from p_expected then return jsonb_build_object('result','changed');end if;
 if p_op='remove' then
  if old.item_id is null then return jsonb_build_object('result','changed');end if;
  delete from supply_work.author_draft_page where item_id=p_item and kind=k and volume_no=p_volume and chapter_no=p_chapter and page_no=p_page;
 else
  if p_checksum is null or p_checksum !~ '^[0-9a-f]{64}$' then return jsonb_build_object('result','invalid');end if;
  if old.item_id is null and (select count(*) from supply_work.author_draft_page where item_id=p_item)>=10000 then return jsonb_build_object('result','limit');end if;
  if k='MANGA' and (p_body is not null or p_image is null or p_image !~ ('^author-drafts/'||p_item::text||'/[a-f0-9-]{36}[.]webp$') or not exists(select 1 from storage.objects where bucket_id='reading-pages' and name=p_image)) then return jsonb_build_object('result','invalid');end if;
  if k='LIGHT_NOVEL' and (p_image is not null or p_body is null or length(btrim(p_body)) not between 1 and 50000 or p_checksum<>encode(sha256(convert_to(p_body,'UTF8')),'hex')) then return jsonb_build_object('result','invalid');end if;
  insert into supply_work.author_draft_page(item_id,kind,volume_no,chapter_no,page_no,body,image_key,checksum) values(p_item,k,p_volume,p_chapter,p_page,p_body,p_image,p_checksum)
  on conflict(item_id,kind,volume_no,chapter_no,page_no) do update set body=excluded.body,image_key=excluded.image_key,checksum=excluded.checksum,saved_at=now();
 end if;
 return jsonb_build_object('result','saved','old_image',old.image_key);
end $function$
;
