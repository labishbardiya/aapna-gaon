-- Keep retry receipts separate so withdrawing a request cannot resurrect it.
create table if not exists mysociety.blood_receipts (
  token text primary key, payload_hash text not null, request_id uuid not null
);
revoke all on mysociety.blood_receipts from public;
