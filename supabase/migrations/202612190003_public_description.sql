alter table mysociety.reports add column if not exists public_description text;
-- Preserve the previously visible text on upgrades. Never replace a reviewed edit.
update mysociety.reports set public_description=mysociety.public_text(description)
where visibility='APPROVED' and public_description is null;
