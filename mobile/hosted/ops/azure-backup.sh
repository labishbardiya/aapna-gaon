#!/usr/bin/env bash
# Run in an ephemeral PostgreSQL 18 Debian job with its own managed identity.
set -euo pipefail
umask 077
ops=$(cd "$(dirname "$0")" && pwd)
export PGSERVICE=gaon_backup PGSERVICEFILE="$ops/service"
export GNUPGHOME="$ops/gpg" BACKUP_DIR="$ops/archive"
mkdir -m700 "$GNUPGHOME" "$BACKUP_DIR"
gpg --batch --import "$ops/key.asc" >/dev/null 2>&1
export RECIPIENT
RECIPIENT=$(gpg --batch --with-colons --list-keys | awk -F: '$1=="fpr"{print $10;exit}')
[[ $(psql -XAtq -v ON_ERROR_STOP=1 -c 'select name from gaon_trial_01.deployment') == "$EXPECTED_BINDING" ]]
archive=$(bash "$ops/backup.sh")
unset PGPASSWORD
cd "$BACKUP_DIR"
# Publish the dump last. Only a complete pair qualifies as a restore point.
python3 - "$archive" <<'PY'
import datetime, json, os, pathlib, re, sys, urllib.request
account = os.environ['BACKUP_ACCOUNT']
assert re.fullmatch('[a-z0-9]{3,24}', account)
client = urllib.request.build_opener(urllib.request.ProxyHandler({}))
identity = os.environ['IDENTITY_ENDPOINT'] + '?resource=https%3A%2F%2Fstorage.azure.com%2F&api-version=2019-08-01'
request = urllib.request.Request(identity, headers={'X-IDENTITY-HEADER': os.environ['IDENTITY_HEADER']})
with client.open(request, timeout=20) as response:
    token = json.load(response)['access_token']
for suffix in ['.checkpoint', '']:
    path = pathlib.Path(sys.argv[1] + suffix)
    url = f'https://{account}.blob.core.windows.net/production/{path.name}'
    headers = {'Authorization': 'Bearer ' + token, 'x-ms-version': '2023-11-03',
               'x-ms-blob-type': 'BlockBlob', 'If-None-Match': '*',
               'Content-Length': str(path.stat().st_size),
               'x-ms-date': datetime.datetime.now(datetime.timezone.utc).strftime('%a, %d %b %Y %H:%M:%S GMT')}
    with path.open('rb') as data:
        put = urllib.request.Request(url, data=data, method='PUT', headers=headers)
        with client.open(put, timeout=180) as response:
            if response.status != 201:
                raise RuntimeError('Archive write failed')
print('Published encrypted archive and checkpoint')
PY
