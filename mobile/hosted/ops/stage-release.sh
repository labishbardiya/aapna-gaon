#!/usr/bin/env bash
# Trusted operator machine only. Signing credentials come from its secret store.
set -euo pipefail
umask 077
cd "$(dirname "$0")/../.."
previous=${1:?previous bundle}
candidate=${2:?new bundle}
[[ "$previous" = /* && "$candidate" = /* && -d "$previous" && ! -e "$candidate" ]]
[[ -z "$(git status --porcelain)" ]]
[[ "$(git rev-parse HEAD)" == "$(git ls-remote origin refs/heads/main | cut -f1)" ]]
: "${GAON_KEYSTORE:?}" "${GAON_STORE_PASSWORD:?}" "${GAON_KEY_ALIAS:?}" "${GAON_KEY_PASSWORD:?}"
node hosted/ops/release.mjs verify "$previous/Gaon-Preview.apk"
node hosted/ops/stage-smoke.mjs "${GAON_STAGE_TEST_FILE:?}" "${GAON_STAGE_OWNER_FILE:?}"
flutter pub get --enforce-lockfile
GAON_SIGN_PILOT=1 flutter build apk --release --no-pub --dart-define=GAON_PREVIEW=true \
  --dart-define=API_URL=https://aapno-gaon-mobile-pilot.vercel.app/api/v1
node hosted/ops/release.mjs stage build/app/outputs/flutter-apk/app-release.apk "$candidate"
node hosted/ops/release.mjs rollback-check "$previous" "$candidate"
