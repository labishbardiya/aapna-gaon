-- Separate from the legacy scan object so rollback cannot publish an OCR transcript.
alter table mysociety.voter_names add column if not exists transcript jsonb;
