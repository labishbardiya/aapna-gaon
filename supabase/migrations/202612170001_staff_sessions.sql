begin;

create table mysociety.staff_sessions (
  token_hash text primary key,
  user_id uuid not null references mysociety.staff_members(user_id) on delete cascade,
  expires_at timestamptz not null
);
create index staff_sessions_expiry on mysociety.staff_sessions (expires_at);
create index staff_sessions_member on mysociety.staff_sessions (user_id);
revoke all on mysociety.staff_sessions from public;

commit;
