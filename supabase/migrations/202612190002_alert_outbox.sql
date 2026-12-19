create table if not exists mysociety.alert_outbox (
  request_id uuid primary key references mysociety.community_board(id) on delete cascade,
  state text not null default 'pending' check (state in ('pending','sending','sent','failed','expired')),
  attempts int not null default 0,
  available_at timestamptz not null default now(),
  lease uuid,
  updated_at timestamptz not null default now()
);
revoke all on mysociety.alert_outbox from public;
create index if not exists alert_ready on mysociety.alert_outbox(available_at)
  where state in ('pending','sending');
