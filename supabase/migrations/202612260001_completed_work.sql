begin;
alter table mysociety.village_posts drop constraint if exists village_posts_kind_check;
alter table mysociety.village_posts add constraint village_posts_kind_check check
  (kind in ('notice','water','power','scheme','expense','facility','contact','event','lost','office','guide','area','work'));
commit;
