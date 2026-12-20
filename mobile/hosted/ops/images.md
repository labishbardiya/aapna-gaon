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

## Neon branch storage

On a dedicated Neon project, use the branch-specific S3 endpoint and credentials
injected by the Vercel integration. Set GAON_STORAGE_PROVIDER=neon on the API
and on the migration job. Do not share these credentials across environments.
Create gaon-private-images separately in each branch and set BlockPublicAcls,
IgnorePublicAcls, BlockPublicPolicy and RestrictPublicBuckets to true. The
adapter checks these settings before access. Object keys are random and reads
still pass through the existing SQL ownership and consent checks.

With GAON_TARGET=staging and the staging integration environment, run
`node mobile/hosted/ops/neon-check.mjs`. It uploads a generated JPEG, checks
anonymous listing and download denial, verifies the authenticated digest,
then removes the object and checks for a 404. Use the migration and read
switches above only after confirming that storage and database belong to
the same project. Keep database copies for rollback and backup recovery.

Before enabling object reads, run `GAON_AUDIT_IMAGES=yes node mobile/hosted/ops/image-audit.mjs`
from the repository root against the dedicated database and matching bucket.
It opens a read only snapshot and downloads every referenced image. Budget for
read traffic and run during a quiet window. Exit 1 means unfinished copies,
pending cleanup, missing rollback data or failed integrity checks. Exit 2
means the audit could not run. Keep reads on the database until the audit is
clean and counts agree with the source. The default audit does not list unreferenced objects.

For reconciliation pause uploads and cleanup, export all pages of the dedicated
bucket listing into a restricted file with one exact object key per line, then
run `GAON_AUDIT_IMAGES=yes node mobile/hosted/ops/image-audit.mjs --inventory < /private/keys`.
The audit holds the listing in memory. Missing or repeated database references
and unreferenced keys outside the cleanup queue cause exit 1. Duplicate or
malformed input causes exit 2. Counts alone cannot establish listing completeness.
Investigate differences against a second complete listing before any cleanup.
The audit never deletes objects or prints keys.

With GAON_COPY_IMAGES=yes on the dedicated API, each authenticated monitored
drain schedules a background batch of up to ten operations. The old 204-only
scheduler skips this work. Watch for “Private image sync failed” in API logs.
Use the operator job above for a backlog. Disable GAON_COPY_IMAGES and
GAON_IMAGE_READS together to return to database copies during storage outages.

## Verified offsite archive and opt-in retirement

New uploads always retain the database copy and remain covered by the regular
encrypted SQL backup. The API never retires bytes by itself. Only retire a
batch during a quiet maintenance window after a current SQL backup and restore
drill and a successful independent object recovery. The SQL backup contains
the object keys needed for recovery. Keep both copies and the decryption key
available for the complete lifetime of the references and retained snapshots.

Use a trusted operator environment with deployment-bound production Neon
credentials, Azure CLI, GPG, and an isolated temporary GNUPGHOME. Import the
approved recovery key directly from the protected operator store. Verify its
fingerprint in RECIPIENT. Never put that key on the API or in CI. The private
photo-recovery Azure container requires narrowly scoped write access for the
archive step and read access for recovery. Remove temporary roles immediately
after use. Disable public access. Do not apply the SQL dump expiry policy to
these objects. Reconcile orphan archives manually against all retained backups
and the applicable data retention requirements. No automatic purge runs.

1. Run `node mobile/hosted/ops/image-archive.mjs archive`. A full Neon inventory
   must reconcile before copying. Each blob is encrypted before upload under a
   deterministic opaque key, created without overwrite, downloaded again,
   decrypted and compared against the original bytes and the key digest.
   Existing objects are reverified on retry.
2. Deploy the archived-image migration and compatible readers everywhere.
   Run `GAON_IMAGE_CHANGE=retire node mobile/hosted/ops/image-archive.mjs retire`
   only after the checks above. Each row requires a fresh object comparison,
   independent decryption and byte-for-byte SQL match. A failed run can be
   repeated. A new upload without an archive keeps its inline bytes.
3. Before rolling back to older readers, disable image copying and object
   reads. Run `GAON_IMAGE_CHANGE=restore node mobile/hosted/ops/image-archive.mjs restore`
   against the correct bound database. It needs only the Azure copy and does
   not contact Neon object storage. Restored bytes invalidate the old key.
   Normal synchronization can repopulate storage later. Verify authorized
   reads before reverting the API. Remove the temporary keyring.

The database read flag alone cannot recover retired copies. Current readers
still use object storage when the database has no bytes. If an object is
unavailable, restore from the archive before switching back. Reclamation
makes space reusable by PostgreSQL after vacuum. It does not guarantee an
immediate reduction in billed storage.
