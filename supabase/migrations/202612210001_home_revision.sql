-- One transactional invalidation token per isolated village schema.
create table if not exists mysociety.home_revision (
  singleton boolean primary key default true check(singleton),
  revision uuid not null default gen_random_uuid()
);
alter table mysociety.home_revision enable row level security;
revoke all on mysociety.home_revision from public;
insert into mysociety.home_revision(singleton) values(true) on conflict do nothing;
create or replace function mysociety.invalidate_home() returns trigger
language plpgsql set search_path=pg_catalog as $$
begin
  update mysociety.home_revision set revision=gen_random_uuid();
  return null;
end
$$;
revoke all on function mysociety.invalidate_home() from public;
do $$
declare tab text;
begin
  foreach tab in array array['reports','report_support','report_events','resolution_evidence',
    'community_board','blood_offers','village_posts','wards'] loop
    execute format('create or replace trigger invalidate_home after insert or update or delete or truncate
      on mysociety.%I for each statement execute function mysociety.invalidate_home()',tab);
  end loop;
end
$$;
