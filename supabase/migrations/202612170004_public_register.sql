begin;
alter table mysociety.reports
  add column public_number bigint generated always as identity unique,
  add column share_photo boolean not null default false,
  add column public_photo boolean not null default false,
  add column public_place text check (length(public_place) between 1 and 120),
  add constraint reviewed_image check (not public_photo or share_photo);
alter table mysociety.village_posts drop constraint village_posts_kind_check;
alter table mysociety.village_posts add constraint village_posts_kind_check check
 (kind in ('notice','water','power','scheme','expense','facility','contact','event','lost','office','guide','area'));
create index register_filter on mysociety.reports(ward_id,status,created_at desc) where visibility='APPROVED';
commit;
