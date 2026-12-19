create table if not exists mysociety.blood_offers (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references mysociety.community_board(id) on delete cascade,
  volunteer_key text not null,
  phone text not null check(phone ~ '^[0-9]{10}$'),
  offered_at timestamptz not null default now(),
  accepted_at timestamptz,
  shared_by uuid references mysociety.staff_members(user_id),
  shared_at timestamptz,
  check ((shared_by is null) = (shared_at is null)),
  check (shared_at is null or accepted_at is not null),
  unique (request_id, volunteer_key)
);
revoke all on mysociety.blood_offers from public;
create index if not exists offers_by_volunteer on mysociety.blood_offers(volunteer_key);
