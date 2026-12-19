# Database recovery

Use a dedicated job host with a private off-host backup mount, restricted libpq
service file, TLS verification and a read-only database user. The backup host
needs only the public GPG key. Verify its full fingerprint out of band. Keep
the decryption key, the original receipt secret and runtime credentials in
separate operator custody. Use one directory per environment, mode 0700.
Never run these scripts in a public CI job with resident records.

## Cloud job host

Use a Linux host with systemd, PostgreSQL 17 client tools, Bash, GnuPG and
the repository at /opt/gaon. Configure a dedicated gaon-backup service user
and group, a private writable /var/lib/gaon-backup directory for its public
keyring, and an off-host POSIX mount at /srv/gaon-backups supporting hard
links and mode 0700. Create a service-owned 0700 directory per environment.
Put the following settings in root-only /etc/gaon/backup.env, replacing
the fingerprint and using absolute paths. The service user must be able to
read the restricted service and password files.

    PGSERVICE=gaon_backup
    PGSERVICEFILE=/etc/gaon/pg_service.conf
    PGPASSFILE=/etc/gaon/pgpass
    GNUPGHOME=/var/lib/gaon-backup
    BACKUP_DIR=/srv/gaon-backups/production
    RECIPIENT=REPLACE_WITH_40_HEX_DIGITS

Use a direct PostgreSQL connection for the exported snapshot. From this
directory, install the service and timers after testing the intended host.

    sudo install -m 0644 gaon-backup@.service gaon-backup*.timer /etc/systemd/system/
    sudo systemctl daemon-reload
    sudo systemctl start gaon-backup@run.service
    sudo systemctl start gaon-backup@health.service
    sudo systemctl enable --now gaon-backup.timer gaon-backup-health.timer

The daily job runs at 02:15 UTC. The hourly job returns failure when the
mount is unavailable or a complete archive pair is missing or stale. Route
failed units and a missing host heartbeat to the external operator monitor.
To pause, disable both timers with systemctl disable --now. Neither the
systemd installation nor the external alert receiver is part of the app.

## Restore verification

Each dump has an encrypted .checkpoint sidecar from the same exported
snapshot. Keep the pair together. Restore verifies all table counts and
row digests including ownership, support links and database photo bytes.
Older archives without a checkpoint require the pre-checkpoint restore
script and manual validation. Never mix them into this automated check.
Run `bash backup-test.sh` to test retention, stale detection, ownership
mismatch rejection and a full restore with fictional records.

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

## Timed monthly rehearsal

Run `bash restore-drill.sh /private/gaon-...dump.gpg` with the paired checkpoint
and decryption key on a disconnected disposable host with encrypted scratch
space, PostgreSQL binaries on PATH and matching extensions. Use a dedicated
unprivileged account and trusted archives only. The script clears inherited
PostgreSQL settings, creates a fresh cluster with a private Unix socket and
no TCP listener, verifies the restore and removes the cluster on exit.
It reports elapsed seconds including initialization and fails above two hours.
Record the result. An interrupted host or failed shutdown can leave private
data in /tmp, so destroy the disposable volume after the drill. This does
not time DNS changes, role grants or application cutover.
