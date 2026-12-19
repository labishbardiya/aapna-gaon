# Private image migration

Start with a dedicated staging Supabase project and a private
gaon-private-images bucket. Deny anonymous and resident storage access,
including list. Test denial with synthetic photos. Never bundle server access
in the app. Set GAON_STORAGE_ORIGIN to the project HTTPS origin and
GAON_STORAGE_TOKEN to the private server credential. Use only matching
environment credentials. The migration requires the dedicated DATABASE_URL.
Set GAON_COPY_IMAGES=yes and run `node mobile/hosted/ops/images.mjs`
periodically for up to 100 cleanup or copy operations per run.

Before enabling GAON_IMAGE_READS=1 on the API, verify object hashes, private
originals, public consent, thumbnails and removal. The API retains its SQL
authorization filters and returns bytes only. Unmigrated images use the DB.
On failure disable the read flag. Keep the DB copy through rollback testing.
Reconcile orphaned objects after interrupted uploads by comparing inventory
with the three image_key columns and pending cleanup. Never purge database
copies until off-host object recovery and orphan reconciliation are verified.
