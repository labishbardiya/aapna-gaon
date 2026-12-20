#!/usr/bin/env bash
# No crawler or active scanner. Inspect one synthetic response on loopback.
set -euo pipefail
work=$(mktemp -d)
python3 -m venv "$work/venv"
"$work/venv/bin/pip" install -q schemathesis==4.36.4
export HOST=127.0.0.1 PORT=3280
export RECEIPT_SECRET=$(openssl rand -hex 32)
node mobile/server/main.mjs &
server=$!
trap 'kill "$server" ${zap:-} 2>/dev/null || true' EXIT
"$work/venv/bin/python" security/contracts.py
cd "$work"
curl -fsSL --retry 3 https://github.com/zaproxy/zaproxy/releases/download/v2.17.1/ZAP_2.17.1_Linux.tar.gz -o zap.tgz
echo '422ef5424c291a6ed7154894e83df3f4e6fbad511465c0ceaf0fc47b0eb24a58  zap.tgz' | sha256sum -c -
tar xzf zap.tgz
key=$(openssl rand -hex 24)
ZAP_2.17.1/zap.sh -daemon -host 127.0.0.1 -port 8090 -config api.key="$key" \
  -config autoupdate.checkOnStart=false >zap.log 2>&1 &
zap=$!
api(){ curl -fsS --max-time 5 -H "X-ZAP-API-Key: $key" "http://127.0.0.1:8090/JSON/$1/"; }
for i in {1..60}; do
  if api core/view/version >/dev/null 2>&1; then break; fi
  sleep 1
done
api core/view/version | jq -e '.version'
curl -fsS --max-time 10 --noproxy '' --proxy http://127.0.0.1:8090 -H 'Content-Type: application/json' \
  -H "x-installation: $(openssl rand -hex 32)" -d '{"action":"init"}' http://127.0.0.1:3280/v1 | jq -e 'has("wards")'
sleep 2
for i in {1..30}; do
  if api pscan/view/recordsToScan | jq -e '.recordsToScan == "0"' >/dev/null; then break; fi
  sleep 1
done
api pscan/view/recordsToScan | jq -e '.recordsToScan == "0"'
api core/view/numberOfMessages | jq -e '(.numberOfMessages|tonumber) > 0'
api core/view/alerts | jq -e '[.alerts[] | select(.risk=="High" or .risk=="Medium")] | length == 0'
