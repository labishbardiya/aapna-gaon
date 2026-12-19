#!/usr/bin/env bash
# Invoke with a read-only libpq service, public recovery key and private backup mount.
set -euo pipefail
umask 077
: "${PGSERVICE:?missing database service}" "${BACKUP_DIR:?missing directory}" "${RECIPIENT:?missing full GPG fingerprint}"
[[ "$RECIPIENT" =~ ^[[:xdigit:]]{40}$ && "$BACKUP_DIR" = /* && "$BACKUP_DIR" != / ]] || exit 2
mkdir -p "$BACKUP_DIR"
cd "$BACKUP_DIR"
archive="gaon-$(date -u +%Y%m%dT%H%M%SZ).dump.gpg"
tmp=$(mktemp .pending.XXXXXXXX)
trap 'rm -f "$tmp"' EXIT
pg_dump --no-owner --no-privileges --no-blobs -Fc -n gaon_trial_01 |
  gpg --batch --no-auto-key-locate --trust-model always --recipient "$RECIPIENT" --encrypt >"$tmp"
test -s "$tmp"
ln "$tmp" "$archive"
# Retain the last 14 days. Prune only after a successful write.
find . -maxdepth 1 -type f -name 'gaon-????????T??????Z.dump.gpg' -mtime +13 -delete
echo "$archive"
