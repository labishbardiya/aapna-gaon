# Hosted Android service

See [Azure recovery](ops/azure-recovery/README.md), [private images](ops/images.md), [backup recovery](ops/backups.md) and [signed releases](ops/release.md).

Aapna Gaon v0.5.0 keeps the public gateway at `https://aapno-gaon-mobile-pilot.vercel.app/api/v1`. The gateway routes to a protected production API and dedicated Neon database. Production started empty with a new receipt secret. Earlier test receipts and sessions belong to the retired pilot.

Use fictional records on isolated staging for all tests. The production gateway sends live alerts. Reports start in review. The read-only viewer can display private photos and landmarks, so restrict it to authorized operators.

## Reviewing complaints

Open **Dashboard → Change password** and enter the current reusable password. Confirm a new passphrase of 15–128 characters without leading or trailing spaces. Save it in a password manager. The change expires that account’s sessions and outstanding access codes. A temporary code cannot replace the current password. The hosted verifier uses the deployment receipt secret for key derivation, so plan credential recovery before replacing that secret.

Gaon-Admin-Password.command on the trusted Mac shows the original generated password only. After an in-app change the launcher will still display the obsolete value. Press Return to clear the window. The pilot accepts this password in the existing code field and the updated password field. Keep it in a password manager and use temporary codes for short-term access. Both paths grant full admin rights for one hour. The app retains the session in memory only.

For initial setup generate a private key with `node mobile/hosted/owner.mjs --create /private/path/owner.key` and pass its absolute path as the third argument to prepare.sh. Only the digest goes to the staged server. Routine deployments can omit the third argument to preserve the current digest. To rotate, create a fresh key at a different path and run prepare.sh with ROTATE_OWNER=yes and the new path. Building that deployment updates the dedicated database and revokes existing sessions. Update the Mac launcher to use the new key after verifying login. Never restore an older staged configuration containing a retired digest.

Run the viewer with `--admin` to generate a single-use code, valid for five minutes. In the hosted app choose Village → Admin sign in. A new code invalidates any earlier unused code. A session expires after an hour. Sign out after use. Keep the code and the viewer on trusted devices.

Review the full description for private data before approval. Decline unsafe reports. Enter a safe public landmark separately. The original landmark stays in the queue. Only select photo publication if the reporter opted in and the image is safe. Older uploads lack consent and cannot publish their photos. Only approved issues have shareable links. Links are public, read-only and grant no ownership. Device history is lost on uninstall or app storage reset.

## Operating the pilot

- Run `GAON_TARGET=production node /absolute/path/to/mobile/hosted/view.mjs` from a private directory containing the Ed25519 private key `view.pem` and the Vercel automation credential `upstream`. Use `--check` for counts only. Keep both files outside the repository with mode 0600. Close the viewer with Control+C.
- The gateway secret PILOT_UPSTREAM is a sensitive production variable. It grants access through Vercel protection for the upstream project. Never copy it to client builds, repo files or logs. The monitor also requires an Ed25519 signature. Rotate the automation credential in the upstream project, gateway and local viewer together. Revoke it at pilot shutdown.
- To recreate the backend bundle, run `bash mobile/hosted/prepare.sh /absolute/empty-directory /absolute/path/to/view.pem` from the repository. Only the public key enters the bundle. Inspect the generated SQL and verify that all table references use the pilot schema. Setup initializes the pilot schema and applies the public register migration once. Subsequent schema changes require separate migrations.
- Link the prepared directory to aapna-gaon-api-production. Stage with `vercel deploy --prod --skip-domain`. Verify unauthenticated denial, signed monitor access, gateway authorization and outbox health before promoting the deployment. Keep the previous deployment for rollback.
- Deploy the gateway directory to the separate aapno-gaon-mobile-pilot project including public/report.html. Verify init, file, private read, duplicate retry, feed privacy and rejection of unauthenticated admin requests after any deployment.
- To retire the pilot, stop the gateway, revoke its automation credential, remove the staged deployment and review trial data retention with the owner before deleting records.

## Preview updates

Build the ARM64 Android preview with package in.aapnogaon.preview, the same pilot signing key, a higher version code, GAON_PREVIEW=true and API_URL=https://aapno-gaon-mobile-pilot.vercel.app/api/v1. Keep cleartext traffic disabled. Check the package, version and signing certificate before publishing. Stage the signed file as public/Gaon-Preview.apk in the gateway deployment directory outside Git. Update public/preview.json in the same release. Verify the hosted SHA-256 against the signed file. Keep both files in subsequent gateway deployments. The download is public. Never include credentials.

Starting with version code 4 the app checks on launch and during foreground refresh, with six hours between successful checks. Android installation requires user action. Aapna Gaon and Gaon Preview have separate package IDs and storage. Preview keeps earlier local demo data separate. Failed reads can retry. Never replay submissions in the background. Availability depends on Vercel, the protected upstream alias, database and internet access. This setup has no uptime guarantee.

## Rollout for the next mobile build

Deploy the gateway first so it suppresses alerts for replies marked `replayed`. Then stage the backend using `prepare.sh`. Setup applies `receipts.sql` to both new and existing pilot schemas. For a standalone database apply `202612190001_blood_receipts.sql` before starting the updated server. Upgrade clients last so the new pagination and announcement actions are available.

Updated clients send a unique submission key per blood request. Concurrent retries return the original request ID. Receipts contain keyed hashes and the ID and survive withdrawal to prevent a late retry from recreating a listing. Older clients without a key lack this guarantee. Delivery remains best effort. Expiry hides requests from active lists after 24 hours without deleting database rows or recalling delivered notifications. Review retention for both requests and receipts before wider rollout.

## Blood request visibility

From Preview 0.3.2 the request form asks for consent to publish the group and posting time. Older clients must update before submitting a blood request. New requests go straight to active with no reviewer. Prior requests that were manually reviewed stay private, as do pending entries. Only a group, timestamp and request ID go into the feed. A requester can withdraw and an admin can close. The next refresh removes the listing and its unread alert. The feed shows the latest 30 active requests. The blood board has pagination. Notifications use the in-app bell on foreground refresh, with read status stored locally.

## Blood alerts from version 0.3.3

The production pilot gateway starts a Vercel background task only after the protected API commits a consented blood request. The gateway builds the alert from a validated blood group, a server-generated request ID and a fixed route. Names, numbers, locations and notes never enter the alert. The public topic gaon_blood_v1 is for this pilot alone. Do not put private data there. Donor registration and updates do not send alerts.

The project aapno-gaon-push-152467ab trusts the production gateway through the gaon-vercel workload identity pool and pilot provider. The gaon-alerts service account can only send messages. Keep OIDC enabled. No private key file is needed. Run node --test mobile/hosted/blood.test.mjs and bash mobile/pilot.sh test before a release. Never send a test to the village topic. Use validation mode and an isolated device topic.

Set GAON_PUBLIC_PUSH_JSON on the production Vercel gateway only. The gateway build generates public/push.json for that project and removes stale copies from staging. Verify the live endpoint after promotion. Obtain its public client settings from the three Firebase app registrations. Map preview to in.aapnogaon.preview, android to in.aapnogaon.mobile and ios to the matching Apple bundle. Each entry has appId and apiKey from the Firebase client configuration. Do not include server credentials. The client checks the hosted settings on startup. Allow notifications and open the app once with internet after installing. If previously denied, enable the blood requests channel in system settings and relaunch.

FCM delivery is best effort. The sender retries a transient 503 once when no Retry-After is present. Check gateway logs for Blood push failed. The durable outbox tracks blood alert retries. Push messages expire after 15 minutes and cannot be withdrawn after delivery. Open the board for current status. For iOS configure Push Notifications on the Apple identifier, provision the signed build, upload an APNs key to Firebase Cloud Messaging and test on hardware. The Android preview does not depend on Apple credentials.

## Issue activity from Preview 0.3.5

Each installation follows one opaque recipient topic. The server calculates
membership from the surviving complaint owner and distinct supporters after
each merge. Only the protected gateway receives the dispatch list. This
prevents overlapping complaint subscriptions matching different FCM batches.

For existing installations first set ISSUE_TOPIC_WARMUP=1 on the protected API.
During this transition the old dispatch path remains active and My issues
registers the new topic alongside the old one. Allow active devices to refresh,
then remove the flag and redeploy. Dormant installations must reconnect once
to receive push again. The in-app history remains available. Measure fanout
latency for large groups before expanding the pilot.

Deploy the gateway before enabling backend dispatch. Test with node --test mobile/hosted/*.test.mjs and bash mobile/pilot.sh test. Use isolated topics for live delivery checks. Never send a test to a resident's actual topic.

### Public submission controls

The pilot assumes multiple residents may share a mobile carrier or village network.
Installation budgets alone cannot bound bursts across new installations. Each write
also consumes a short, independent network allowance for its category. Emergency
requests have a separate installation burst allowance. These limits reduce bursts
without verifying a resident's identity or protecting against distributed abuse.
The thresholds in public-limits.mjs are initial pilot settings. Measure false
positives under representative carrier traffic before expanding the pilot.

Roll out the gateway first, then the protected API. Keep deployment protection
enabled. The gateway derives a keyed tag from Vercel's edge address using the
existing upstream secret. The protected API accepts this tag only via that
gateway. A missing tag stops new public submissions with 503. Local API tests
use the socket peer and ignore forwarded headers. A proxy in front of the
gateway can pool many users into one bucket. Check the trust boundary before
changing ingress. Do not log network tags, addresses, payloads or credentials.

Monitor aggregate 429 counts by category and missing scope errors. On 429 wait
for the window to reset, then retry the same submission key. Reads and withdrawals
remain available. For repeated 503s verify gateway rollout and edge headers, or
roll back the protected API first. Investigate unusually high shared network
rejection rates before adjusting budgets. Test only with disposable data and
mocked notifications. Keep incident evidence in private operator channels.

### Blood alert recovery

Set a new shared OUTBOX_SECRET on the protected backend and the gateway. Set
CRON_SECRET on the gateway and set the same value in the GitHub Actions
secret GAON_WORKER_TOKEN. The Azure timer runs every minute.
Keep recover-alerts.yml for manual recovery. Both workers use the gateway's
CRON_SECRET. Update Key Vault and the fallback secret together on rotation.
The gateway attempts the first delivery immediately. The manual workflow
expects HTTP 204, while the Azure timer requires HTTP 200 and queue counters.
See [Azure recovery](ops/azure-recovery/README.md) for monitoring and rollback.

Deploy the backend first,
then the gateway. Only the new gateway opts into durable dispatch. Keep the
backend and recovery worker running to drain queued events during a rollback.
Verify in an isolated staging environment using mocked FCM only.

The immediate worker and scheduled recovery use a 90 second lease. Each run
of /api/drain claims up to four jobs. Check aggregate counts by state and the
oldest available_at in gaon_trial_01.alert_outbox. Monitor failed jobs, overdue
pending jobs and 503 responses. Investigate identity, scheduler and provider
errors before retrying. After five claims, failure is terminal. Do not replay
the submission. A withdrawn request cascades its job away. The worker checks
eligibility again before dispatch. FCM acceptance followed by lost acknowledgement
can still cause another delivery attempt with the same notification tag. No
worker can recall a message already accepted by the provider.

## Dedicated API cutover (#57)

Keep the public gateway URL. Set GAON_TARGET to staging only on a separate test gateway.
Use separate database, viewer, receipt, protection bypass and outbox secrets there.
Real sends require the production gateway project ID and production environment.
Verify both new API domains against the allowlist and require deployment protection
before routing any traffic. Test staging using fictional records and mocked delivery.

For production, pause writes and retry workers. Configure private libpq services
with verified TLS and session connections. Run
`bash mobile/hosted/copy-schema.sh pilot gaon_prod` before the first production
build. It streams just gaon_trial_01 into an empty schema. While writes
remain paused, compare counts, row contents and sequence positions again with
`bash mobile/hosted/copy-schema.sh pilot gaon_prod --verify-only` before
running new migrations. A mismatch blocks promotion. Rehearse offline with
`bash mobile/hosted/ops/copy-schema-test.sh`. Reapply least-privilege
grants for the new runtime role. Preserve RECEIPT_SECRET and the schema name.
Compare a known receipt and session, support history, photos and outbox state
through the protected endpoint. Verify anonymous requests are denied there.
Deploy the gateway with GAON_TARGET=production and matching PILOT_UPSTREAM and
OUTBOX_SECRET together. Smoke-test before reopening writes. On failure restore
the previous gateway deployment while writes are paused. After any new writes,
freeze traffic and reconcile deltas before rollback. Never replay sent alerts.

## Alternative scheduler for Supabase only

Enable pg_cron, pg_net and Vault on the dedicated project only. As the operator,
store the matching gateway origin in Vault as gaon_gateway and its independent
CRON_SECRET as gaon_worker. Never reuse production credentials in staging.
Run hosted/ops/recovery.sql after the API and gateway are ready. Inspect
gaon_trial_01.recovery_health every minute from the private operator monitor.
Alert on null or ten-minute-old last_success, overdue_seconds above 180 or
any failures_24h. Inspect cron.job_run_details, the protected gateway and FCM
identity before replaying anything. A 204 confirms worker reachability only.
Check the queue separately. Disable the GitHub schedule only after two
successful heartbeats and a simulated staging retry. To roll back, re-enable
the old worker and run `select cron.unschedule('gaon-recover')`.
Test the SQL with psql -X -f hosted/ops/rehearse.sql on a new temporary database.

## Individual administrators

Reserve the original owner and its single-use codes for the owner. Give each
other administrator a fresh UUID v4, recorded with their identity in the
operator password manager. Generate one private file per person using
`node hosted/owner.mjs --create /private/path/key` from mobile. With the
correct dedicated DATABASE_URL set, run
`node hosted/admin.mjs create UUID /private/path/key`. Transfer the password
privately and use the existing admin sign-in field. Never commit key files.
Use rotate with a new file or revoke with just the UUID. Both invalidate that
account's sessions and codes. Ownership stays intact. Do not reuse UUIDs.
All operator tools that open a database connection (admin.mjs, images.mjs and
image-audit.mjs) verify the pinned deployment binding before any work, so a
wrong target fails closed instead of mutating or reading another village.

Inspect gaon_trial_01.admin_audit as a restricted operator. It records
successful actions, actor UUID, time and selected target UUIDs. Resident
contact reveals record the pair UUID without storing a resident identifier.
No raw credentials, numbers, submitted text or request bodies are audit fields.
Run `bash hosted/ops/admin-test.sh` for isolated setup and session tests.

## Village isolation

Use a separate API project and database per village and environment. On the
dedicated API set GAON_VILLAGE to the stable slug, GAON_TARGET to staging or
production, and GAON_GATEWAY_SECRET to 32 random bytes encoded in lowercase
hex. Set the same access secret only on its corresponding gateway. Retain
deployment protection. A new database is pinned to this tuple during setup.
Verify the empty target before the first build. A different project, village
or environment cannot claim an already pinned database. Restore drills keep
the original binding. Never change the binding to repurpose resident data.

Use separate staff credentials, viewer keys, object storage and push projects.
The pilot app still uses a fixed gateway and Firebase project. New villages
need their own app configuration, gateway allowlist and sender identity before
onboarding. Never accept a tenant selector or storage origin from a request.

### Staging smoke test

Use the isolated staging gateway only. Configure its own GAON_TEST_SECRET
(random 32 bytes in hex) and GAON_TARGET=staging. It rejects requests without
the test header, strips internal dispatch metadata and skips live pushes.
The staging API requires a separate GAON_GATEWAY_SECRET shared only with
that gateway. Never put these credentials in an APK. Run
`node hosted/ops/stage-smoke.mjs /private/test-key /private/stage-owner`
from mobile. The test uses synthetic contacts, verifies both directions of
the exchange, withdraws the request and signs out. The dedicated Neon test
database does not validate Supabase Storage, Vault, pg_net or cron.

### Rehearse a two-village cutover

After npm ci, run `bash mobile/hosted/ops/tenant-test.sh` with the PostgreSQL
tools on PATH. The script builds two independent hosted APIs with throwaway
credentials and the same fictional installation. It creates a pilot, a new
database for the first village and a second village on a temporary Unix socket.
It copies only the pilot schema, checks both tenants through their API handlers
and simulates routing back before residents can write to the destination.
A successful run preserves report ownership, private image bytes, admin
sessions and issue notification topics. It rejects a foreign gateway key,
admin password, session and photo lookup. All temporary fixtures are removed
on exit. The drill then files a new report after cutover, checks the pilot lacks it,
and restores the frozen destination to a fourth database under the same
binding. It checks receipt ownership, activity, session access and private
photo bytes there, and denies access through the second village. Live
storage buckets, push delivery, DNS and traffic switches are excluded.
If both sides accepted writes, reconcile the differences before rerouting.

### Database scheduler monitoring

For the database scheduler only, evaluate
`select heartbeat_missing, delivery_alert from gaon_trial_01.recovery_monitor`
every minute from an independent monitor. Treat a failed query as unknown
health and page on either flag. Check scheduling, the gateway response and
credentials if no successful heartbeat arrived for ten minutes. Check the
queue for terminal failures or work delayed by more than three minutes.
Never resubmit a resident request. Confirm a fresh heartbeat after recovery.
The view does not configure a paging destination. For Azure use its separate
Application Insights monitor.

Dedicated deployments check the database binding on every new physical
connection to the API, monitor and delivery pools. Grant the runtime role
SELECT on gaon_trial_01.deployment and keep provisioning privileges separate.
Recycle connection pools after any routing change. A mismatch must stop
cutover. Verify the database, village, target and project settings before
retrying. Never repair a mismatch by editing the binding to match a new URL.
