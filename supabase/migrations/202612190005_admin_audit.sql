create table if not exists mysociety.admin_audit (
  id bigint generated always as identity primary key,
  happened_at timestamptz not null default clock_timestamp(),
  actor uuid references mysociety.staff_members(user_id),
  action text not null,
  target uuid,
  check (actor is not null or action='matchContact')
);
revoke all on mysociety.admin_audit from public;
create index if not exists audit_by_actor on mysociety.admin_audit(actor,happened_at);
