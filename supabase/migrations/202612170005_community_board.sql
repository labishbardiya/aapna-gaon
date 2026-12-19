begin;
alter table mysociety.reports add column department text, add column private_name text, add column private_phone text;
create table mysociety.community_board (
 id uuid primary key default gen_random_uuid(),
 owner_key text not null,
 kind text not null check(kind in ('lost','found','donor','need')),
 title text not null, detail text not null, place text not null,
 person text not null, phone text not null, image bytea,
 state text not null default 'pending' check(state in ('pending','active','closed')),
 created_at timestamptz not null default now(),
 reviewed_by uuid references mysociety.staff_members(user_id),
 check (kind in ('lost','found') or image is null)
);
revoke all on mysociety.community_board from public;
create index board_by_kind on mysociety.community_board(kind,state,created_at desc);
create index board_by_owner on mysociety.community_board(owner_key);
create unique index board_donor on mysociety.community_board(owner_key) where kind='donor' and state<>'closed';
commit;
