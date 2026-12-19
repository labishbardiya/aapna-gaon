-- Keep a database copy while the migration is reversible.
alter table mysociety.report_photos add column if not exists image_key text;
alter table mysociety.resolution_evidence add column if not exists image_key text;
alter table mysociety.community_board add column if not exists image_key text;
create table if not exists mysociety.image_cleanup (path text primary key);
revoke all on mysociety.image_cleanup from public;
create or replace function mysociety.remove_image() returns trigger language plpgsql as $$
begin
  if old.image_key is not null then
    insert into mysociety.image_cleanup(path) values(old.image_key) on conflict do nothing;
  end if;
  if tg_op='DELETE' then return old; end if;
  new.image_key=null;
  return new;
end $$;
create or replace trigger expire_report_photo before delete or update of image on mysociety.report_photos
for each row execute function mysociety.remove_image();
create or replace trigger expire_evidence before delete or update of image on mysociety.resolution_evidence
for each row execute function mysociety.remove_image();
create or replace trigger expire_board_image before delete or update of image on mysociety.community_board
for each row execute function mysociety.remove_image();
