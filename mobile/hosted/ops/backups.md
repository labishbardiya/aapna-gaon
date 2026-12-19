# Database recovery

Use a dedicated job host with a private off-host backup mount, restricted libpq
service file, TLS verification and a read-only database user. The backup host
needs only the public GPG key. Verify its full fingerprint out of band. Keep
the decryption key, the original receipt secret and runtime credentials in
separate operator custody. Use one directory per environment, mode 0700.
Never run these scripts in a public CI job with resident records.

Example operator crontab after setting PGSERVICE, BACKUP_DIR, GNUPGHOME,
RECIPIENT and PATH in the job environment

    15 2 * * * /bin/bash /opt/gaon/mobile/hosted/ops/backup.sh

Target at most 24 hours of data loss and a two-hour restore. Alert on job
failure or no new archive in 25 hours. Keep immutable storage copies for the
same 14-day period. Validate access and rehearse monthly. These are targets
until measured in the dedicated environment.

Use an empty disconnected database with extensions matching the source and a
service named gaon_restore_drill. Disable outbound network, retries and cron.
Use only a trusted archive from restricted storage. Run
`PGSERVICE=gaon_restore_drill bash restore.sh /private/gaon-...dump.gpg`.
Discard a failed restore. Compare counts and known receipt ownership,
supporter history and photo checksums against the backup checkpoint. Reapply
role grants and invalidate stale login sessions before any promotion. Reconcile
writes and alert receipts separately to prevent duplicate pushes. Drop the
isolated drill database after verification.
