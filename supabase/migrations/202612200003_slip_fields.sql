-- Source field crops are returned only for one selected slip.
alter table mysociety.voter_names add column if not exists details jsonb;
