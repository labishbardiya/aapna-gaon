#!/usr/bin/env bash
set -euo pipefail
# Fail instead of silently writing to local disk if the mount drops.
mountpoint -q /srv/gaon-backups || { echo 'Backup mount unavailable' >&2; exit 1; }
[[ "$BACKUP_DIR" == /srv/gaon-backups/* && "$(realpath -e "$BACKUP_DIR")" == "$BACKUP_DIR" ]] || exit 2
ops=$(cd "$(dirname "$0")" && pwd)
case "${1:-}" in
  run) exec bash "$ops/backup.sh" ;;
  health) exec bash "$ops/backup.sh" --check ;;
  *) exit 2 ;;
esac
