create table if not exists mysociety.voter_names (
  token text primary key,
  ward smallint not null,
  label text not null,
  keys text[] not null,
  variants text[] not null,
  house_key text,
  serial int not null,
  unique(ward,serial)
);
alter table mysociety.voter_names enable row level security;
revoke all on mysociety.voter_names from public;
create index if not exists voter_prefixes on mysociety.voter_names using gin(keys);
create index if not exists voter_variants on mysociety.voter_names using gin(variants);
