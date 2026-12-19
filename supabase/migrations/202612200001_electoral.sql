create table if not exists mysociety.electoral_slips (
 lookup text not null,
 ward smallint not null check (ward between 1 and 9),
 serial integer not null check (serial>0),
 image text not null,
 primary key (lookup,ward,serial)
);
alter table mysociety.electoral_slips enable row level security;
revoke all on mysociety.electoral_slips from public;
