-- Apply at read time so earlier reports are covered and staff retain the original.
-- Reviewers still need to check names, addresses and unusual contact formats.
create function mysociety.public_text(body text)
returns text language sql immutable strict parallel safe
as $$
  select regexp_replace(
    regexp_replace(body, '[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+', '[email]', 'g'),
    '[+]?[(]?[0-9०-९]([[:space:]().-]*[0-9०-९]){9,}', '[phone]', 'g'
  )
$$;
