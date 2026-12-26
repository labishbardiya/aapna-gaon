# Signed pilot updates

From mobile on a trusted release machine, use the existing pilot keystore
and set GAON_SIGN_PILOT=1, GAON_KEYSTORE (absolute path), GAON_STORE_PASSWORD,
GAON_KEY_ALIAS and GAON_KEY_PASSWORD via the operator secret store. Keep
credentials out of source control, forks, logs and command arguments.
Run `flutter build apk --release --dart-define=GAON_PREVIEW=true --dart-define=API_URL=https://aapno-gaon-mobile-pilot.vercel.app/api/v1`.
The pilot app ID and camera authority must match the installed preview.

Put aapt2 and apksigner on PATH. Run
`node hosted/ops/release.mjs stage build/app/outputs/flutter-apk/app-release.apk /private/new-directory`.
The preflight requires a clean main commit, successful CI for that SHA, the
expected signing certificate and an increasing code matching pubspec.yaml.
It stages one immutable APK and its manifest. Smoke-test staging first with
the matching API and an isolated client build, then check an in-place upgrade
on a test phone. Publish the same bytes to GitHub and promote the gateway
bundle atomically. Run `node hosted/ops/release.mjs verify /private/new-directory/Gaon-Preview.apk`.
Stop promotion on any mismatch. Never overwrite an existing tag.

Keep the previous API compatible through an additive migration window.
Roll back the gateway as a unit to stop further downloads. Already upgraded
Android installations need a higher version code even for reverted code.
Never undo database changes by restoring a snapshot over new writes.

Before promotion, retain both complete staging directories and run
`node hosted/ops/release.mjs rollback-check /private/previous /private/candidate`.
This offline check verifies both APK signatures, package IDs, version ordering
and manifest contents without contacting the gateway. Keep the previous
bundle from the last verified publication. The check cannot establish its
deployment history or schema compatibility. In staging, exercise both API
versions against the migrated schema with fictional receipts and confirm
the previous gateway can still serve its matching APK before promotion.

## Automated staging

Set GAON_STAGE_TEST_FILE and GAON_STAGE_OWNER_FILE to absolute paths of
isolated staging credentials. After the version bump passes main CI, run
`bash hosted/ops/stage-release.sh /private/current /private/candidate`
from mobile with the signing settings above. It verifies the current hosted
release, exercises the isolated API, builds the signed candidate and checks
both bundles. A nonzero exit blocks promotion even if a directory exists.
Keep publication separate until the device upgrade check passes.

### GitHub download delivery

After publishing the signed versioned asset, run
`node hosted/ops/prepare-delivery.mjs /private/gateway-copy /private/candidate`
from mobile. The gateway copy must contain no APK. This checks the public release
digest and streams the asset before writing its manifest and temporary redirect.
Deploy those files together. Check the existing Android download URL with
`release.mjs verify` after promotion. Roll back by promoting the prior gateway.
Keep the repository manifest and redirect version in sync.

### Notify subscribed phones

After promotion, open [Send app update](https://github.com/labishbardiya/aapna-gaon/actions/workflows/announce-update.yml)
and choose **Run workflow** on main. The first job verifies the current release without sending.
Check the version in the pending job. Choose **Review deployments** and approve
**release-notifications** to send, or reject to stop. Repository write access is required to start a run.
The repository owner is the initial reviewer. Manage reviewers in Settings → Environments.
The protected job checks the release again and validates the message with Firebase before sending.
The workflow uses short-lived Google identity and a fixed bilingual message.
Existing Android builds share one village subscription, including phones that already updated.
FCM acceptance does not confirm device delivery.

The workflow requires the latest release, live manifest, repository manifest, redirect and downloaded bytes to match.
It creates the tag announced/vVERSION before the actual send. An existing tag skips approval and sending. The run summary shows “Already announced or attempted”.
If a send times out, preserve the tag and investigate the run. Do not resend on an unknown result.
The tag records a send attempt. The workflow log records Firebase acceptance.
