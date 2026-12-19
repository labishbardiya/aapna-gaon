begin;
-- Mobile roles are derived from authenticated identity and current administrator membership.
create table mysociety.mobile_sessions (
  token_hash text primary key, user_id uuid not null references mysociety.staff_members(user_id) on delete cascade, expires_at timestamptz not null
);
create index mobile_expiry on mysociety.mobile_sessions(expires_at);
create table mysociety.mobile_limits (
  bucket text primary key, attempts integer not null, expires_at timestamptz not null
);
alter table mysociety.reports
  add column owner_key text,
  add column mobile_key uuid unique,
  add column mobile_hash text,
  add column merged_into uuid references mysociety.reports(id),
  add column confirmed_at timestamptz,
  add column assisted boolean not null default false,
  add constraint different_parent check (id <> merged_into);
create index mobile_author on mysociety.reports(owner_key);
create index mobile_parent on mysociety.reports(merged_into);
create index mobile_candidates on mysociety.reports(ward_id,category,created_at desc)
  where visibility='APPROVED' and status<>'RESOLVED' and merged_into is null;
create index support_by_user on mysociety.report_support(reporter_key);
create table mysociety.village_posts (
  id bigint generated always as identity primary key,
  kind text not null check(kind in ('notice','water','power','scheme','expense','facility')),
  title text not null, detail text not null, amount integer check(amount>0),
  scheduled_for date, ward_id integer references mysociety.wards,
  author_id uuid not null, created_at timestamptz not null default now(),
  check ((kind='expense')=(amount is not null)),
  check (kind not in ('power','water') or scheduled_for is not null),
  check (kind <> 'facility' or ward_id is not null)
);
create table mysociety.certificate_requests (
  id uuid primary key default gen_random_uuid(), owner_key text not null,
  kind text not null, detail text not null, status text not null default 'REQUESTED'
  check(status in ('REQUESTED','READY','DECLINED')), reply text, reviewed_by uuid,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index certificates_owner on mysociety.certificate_requests(owner_key,created_at desc);
revoke all on mysociety.mobile_sessions,mysociety.mobile_limits,mysociety.village_posts,mysociety.certificate_requests from public;
commit;
