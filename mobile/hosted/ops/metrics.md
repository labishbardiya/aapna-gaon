# Pilot monitoring

GAON_METRICS=1 enables structured protected API timing and the public session
counter on their respective projects. Keep the client build flag
--dart-define=GAON_METRICS=true off until the pilot privacy notice covers
diagnostics and the gateway is ready. No installation or auth headers are sent
to the session endpoint. Platform access logs may still contain IP addresses.
Restrict operator access and retention. Never export raw access logs.

Group api records into five-minute windows. Check status >=500 above 1%,
p95 ms above 1500 or sustained waiting above zero. Inspect database contention
and deployment changes before scaling. Verify the last known healthy build
before rollback. For queue age and heartbeat see recovery_health in README.

Calculate previous_flutter_session clear / total over a rolling day. Investigate
a drop below 99% against a staged release. These untrusted counters cover
reported Flutter errors from returning clients only. They miss native crashes,
devices that never reopen, early startup and connectivity failures. Never use
them to identify residents. Verify an injected staging error and synthetic API
failure before enabling paging. No external alert channel is configured here.

## Inspect a gateway window

From the repository root, point GATEWAY_DIR to the linked Vercel gateway
directory. Use staging for the test project or pilot for the public gateway.

```sh
set -o pipefail
vercel logs function-invocations --cwd "$GATEWAY_DIR" -e production --since 5m --limit 10000 --json |
  node mobile/hosted/ops/api-health.mjs staging
```

Only aggregate values are printed. The script rejects an incorrect project,
a missing summary, partial pagination or excluded intervals (exit 2).
Shorten the time window if it exceeds the record limit. Idle windows are
reported separately. Exit 1 means more than 1% failures or a p95 above
1,500 ms. These measurements cover gateway function duration, including
upstream calls and background work. They do not measure handset latency.
Check request volume, cold starts, database region and worker health before
rolling back. A small sample may include only a single cold invocation.

## Evaluate a combined Azure monitoring window

Pipe JSON lines to `node mobile/hosted/ops/window-health.mjs staging` or use
`pilot` for the separate pilot stream. Supply exactly one api-health summary
for the last five minutes, every gaon_recovery counter in the last ten minutes
and previous_flutter_session counters for the last day. The trusted collector
must select these time ranges and verify the timer target. Preserve observedAt (Unix milliseconds).
Add the matching target field to session metrics
from the source project. Never pipe raw logs. Deploy the updated timer first and allow ten minutes for old records to expire.
Stale heartbeats are ignored. This check cannot detect replay within the window
or a truncated source export. Use only with the independent Azure timer.

Exit 1 indicates an alert, 2 indicates invalid inputs. Route both to the
operator. Investigate a missing tick using the Azure timer runbook before
retrying. Null percentages indicate absent client telemetry. The clear rate is
for returning Flutter sessions only and does not measure native crashes.

## Capacity alerts

Run `python3 mobile/hosted/ops/azure-budget.py` to read the three Azure budget
thresholds. On the INR student subscription, `--apply` configures a ₹500 monthly
notification reference across only the app's three resource groups. At 50, 75
and 90 percent Azure notifies the existing on-call group and subscription owner.
It neither authorizes purchases nor shuts down the app. Cost data can lag.

For personal quota alerts on macOS, run
`bash mobile/hosted/ops/install-usage-watch.sh /absolute/vercel /absolute/linked-production-api`
from a trusted operator checkout with the locked Node dependencies installed.
The installed copy reads six Vercel team allowances plus production database size
and current-month continuous uptime every six hours while logged in. It uses the
operator's existing CLI session. No personal token goes to GitHub or Azure.
Keep the linked directory and CLI installed. Reinstall after moving either one.
Only threshold bands persist. Missing readings produce a separate alert.
The compute estimate assumes 0.25 CU since the last restart or UTC month start,
whichever is later. It misses higher CU usage and earlier runs. Check actual CU
and egress in the Neon console before making a billing decision.
The app and Azure budget continue while this computer is off. Desktop quota
alerts resume on login. To disable them, run
`launchctl bootout gui/$UID/in.aapnogaon.usage` and remove the matching plist
from the user's Library/LaunchAgents folder.
