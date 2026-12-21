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

## Scheduled Azure Container Apps job

A Consumption job in a WorkloadProfiles environment can run the same snapshot
and checkpoint scripts without maintaining a Linux VM. Use a separate private
storage account with shared keys and public blob access disabled. Create a
production container with 14 days of immutability and a lifecycle rule that
deletes block blobs with prefix `production/gaon-` after 14 days. An unlocked
retention policy still permits an operator to change it. Scope Storage Blob
Data Contributor for the job's managed identity to this container. Give the
recovery operator Storage Blob Data Reader.

Use a disposable Linux replica with PostgreSQL 18 clients, Python 3, CA
certificates, Bash, GNU find and GnuPG. The job runs at `15 2 * * *` UTC with
two retries, one replica, a 20 minute timeout and no persistent volume.
Bundle azure-backup.sh, backup.sh and backup-checkpoint.sql in a new directory
alongside the operator-verified public key key.asc and a libpq service file
named service. Use a direct endpoint, verify-full with the OS trust store,
and a role restricted to usage and select on the village schema, tables and
sequences. Set its default transaction mode to read only. Recheck grants
whenever a migration adds tables. Inject PGPASSWORD from the job secret,
BACKUP_ACCOUNT from the storage account name and EXPECTED_BINDING from the
dedicated village/environment/project tuple. Keep the private key off the job.

Run `bash azure-backup.sh` once per replica. Verify a manual execution before
relying on the schedule. Blob uploads use the managed identity over HTTPS.
Each write requires an unused name. The dump is published after the checkpoint.
Ignore incomplete pairs and investigate the job if either file is missing.
Download both matching files with operator credentials and run the timed
restore rehearsal above. Alert on failed executions and missing backups.

## Export with row security

Use a dedicated non-owner login named `gaon_backup_reader` with no elevated
roles or bypass privileges. Configure the service name `gaon_backup`.
Run `backup-access.sql` as the application owner after applying migrations.
The hosted setup includes this step if the role exists. It grants only schema
usage and read access on the application tables and sequences. Each table
gets a SELECT policy limited to that reader. Include `backup-preflight.sql`
in the job bundle alongside the checkpoint script. A missing grant or
policy must stop the job before it publishes an incomplete archive.

Both export and checkpoint use row security with the restricted service.
Other services retain the original owner-mode behaviour. The isolated
drill creates a non-login placeholder for the policy target. Before a
manual restore into a different cluster provision that same placeholder,
restore as the table owner, then separately configure the backup login and
run the access script. Archive restores omit grants. Rehearse these steps
after schema changes. Keep image rollback copies until a separate object
restore has been verified.

## Verify scheduled exports

The hourly Logic App should require the latest scheduled job once its 45-minute
grace period ends at 03:00 UTC. Manual runs still provide usable archives.
Only the scheduled run counts toward unattended coverage.

Pipe the Azure job executions response into
`node mobile/hosted/ops/backup-watch.mjs --history` to check the expected run.
This check relies on the observed Container Apps execution name suffix (UTC
Unix minutes). Check that convention again if the job name or schedule changes.
An unexpected name fails the check. Continue to restore encrypted pairs
independently since execution status alone cannot establish integrity.

Before updating the watcher, save its current configuration in a private
directory. Pipe the workflow GET response into
`node mobile/hosted/ops/backup-watch.mjs` and validate the generated PUT
body with the Azure Logic Apps validation endpoint. Deploy to the original
workflow and verify a run, its managed identity and alert routing. To roll
back, restore the previous workflow definition on the same resource.
