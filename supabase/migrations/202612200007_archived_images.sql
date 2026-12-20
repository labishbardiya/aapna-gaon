-- Preserve a verified external reference only for an explicit archive transition.
-- Ordinary replacement or deletion still queues cleanup of the old object.
alter table mysociety.report_photos alter column image drop not null;
alter table mysociety.resolution_evidence alter column image drop not null;
do $$
declare
  t text;
  requirement text;
begin
  foreach t in array array['report_photos','resolution_evidence','community_board'] loop
    if not exists(select from pg_constraint where conname='external_image_guard'
        and conrelid=format('mysociety.%I',t)::regclass) then
      requirement=case when t='community_board'
        then 'image_key is null or kind in (''lost'',''found'')'
        else 'image is not null or image_key is not null' end;
      execute format('alter table mysociety.%I add constraint external_image_guard check (%s)',t,requirement);
    end if;
  end loop;
end $$;

create or replace function mysociety.remove_image() returns trigger language plpgsql as $$
begin
  if tg_op='UPDATE' and old.image_key is not null and new.image_key=old.image_key
     and old.image is not null and new.image is null
     and current_setting('gaon.retire_verified_key',true)=old.image_key
     and right(old.image_key,69)='/' || encode(sha256(old.image),'hex') || '.jpg'
  then return new; end if;
  if old.image_key is not null then
    insert into mysociety.image_cleanup(path) values(old.image_key) on conflict do nothing;
  end if;
  if tg_op='DELETE' then return old; end if;
  new.image_key=null;
  return new;
end $$;
