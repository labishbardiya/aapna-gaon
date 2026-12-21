# Azure recovery timer

Use this independent scheduler **or** the Supabase scheduler. The worker runs
on Azure. The app and database do not need to be on the operator's computer.

1. Deploy the API with the outbox health operation, then the gateway with
   the monitored drain endpoint. Its original clients still receive HTTP 204.
2. In a separate Node.js Azure Function App for staging, configure the timer
   storage account (`AzureWebJobsStorage`), Application Insights, GAON_TARGET
   set to staging, and GAON_WORKER_TOKEN as a Key Vault reference to the
   staging gateway CRON_SECRET (at least 32 characters). Never put a production
   credential in staging. Deploy only this directory with dependencies from
   `npm ci --omit=dev`. No public HTTP function or database password is needed.
3. Use the following scheduled query in the **dedicated staging Application
   Insights resource**. Evaluate every five minutes over ten minutes, alert when
   the returned row count is above zero and route to the on-call action group.
   The query also covers failed function executions. The timer logs
   only counts and age. A failed HTTP request emits no heartbeat.

```kusto
traces
| where timestamp > ago(10m)
| extend event=parse_json(message)
| where tostring(event.metric) == "gaon_recovery"
| where tostring(event.target) == "staging"
| where unixtime_milliseconds_todatetime(tolong(event.observedAt)) between (ago(10m) .. now())
| summarize ticks=count(), failures=max(toint(event.failures)), overdue=max(toint(event.overdue))
| where ticks == 0 or failures > 0 or overdue > 180
| union (requests | where timestamp > ago(10m) and success == false | summarize failed=count() | where failed > 0)
```

4. Verify successful heartbeat logs, stop the staging timer and verify the
   missing-heartbeat alert, restart and confirm recovery. Use synthetic jobs
   only. The isolated staging gateway consumes jobs with a mock sender and
   cannot prove push delivery. Test terminal failure and delayed retry with
   the repository tests. Never submit a public request as a test.
5. Before production, check Azure subscription eligibility, usage and alert
   pricing. Use a distinct Function App, storage, Insights and production
   secret with GAON_TARGET set to production. Change the query target to
   "pilot" in that resource. Deploy the updated timer before changing alerts. Verify at least two heartbeats
   and the monitor before retiring GitHub scheduling. Keep manual recovery
   available. Roll back by restoring GitHub scheduling and disabling the
   Azure timer. Do not replay accepted alerts.

If overdue work exceeds 180 seconds, inspect worker failures, gateway reachability
and deployment settings. Failures count terminal jobs from the past 24 hours.
Investigate FCM credentials and lease timeouts before retrying. The timer
does not retry its own HTTP requests. Pending jobs are picked up next minute.

## Verify the monitor without sending alerts

Run the query in Logs on the dedicated resource. A healthy window returns
no rows. Insert `| where false` immediately after `traces` in a temporary
copy of the query to simulate losing all heartbeats. Expect a row with
`ticks == 0`. Restore the original query and verify a healthy window.
This checks query behavior only. Verify the configured notification
destination separately. Allow for log ingestion and evaluation delays.

## Staging test windows

Keep the dedicated staging Function App **stopped** between test windows.
The staging gateway, API, database and synthetic smoke tests remain available.
A database query wakes the compute. With no other activity, it can sleep again
after the provider's idle interval. Leave the production worker and its
heartbeat rule enabled continuously.

Before testing, verify the staging Function App has only the gaonRecovery
timer and that its GAON_TARGET setting is staging. Check for a staging-only
missing-heartbeat rule. Enable that rule only during the rehearsal. Prefer
running the staging Insights query above manually for temporary tests.
Use the following from a trusted Bash shell with Azure CLI access.

```bash
(
  set -euo pipefail
  stage=(-g rg-gaon-staging-worker -n gaon-staging-worker-2291)
  target=$(az functionapp config appsettings list "${stage[@]}" \
    --query "[?name=='GAON_TARGET'].value | [0]" -o tsv)
  test "$target" = staging
  trap 'az functionapp stop "${stage[@]}"' EXIT
  az functionapp start "${stage[@]}"
  # Run the synthetic staging drill and check at least two heartbeat records.
  read -r -p 'Press Enter to stop the staging timer after the drill. '
)
az functionapp show -g rg-gaon-staging-worker -n gaon-staging-worker-2291 \
  --query state -o tsv
```

Confirm the final state is Stopped, including after any interrupted rehearsal.
If the shell was killed before cleanup, issue the same stop command manually.
The monitored production tick reads health first, which also schedules image
maintenance. It attempts up to four outstanding jobs. Counts describe the
backlog at the start of the tick, so new failures are visible on the next tick.
An idle tick uses one gateway and one API invocation. The manual emergency
workflow retains its original four claim attempts and HTTP 204 response.

## Optional sleep between events

Configure GAON_WAKE_URL on the API only. Use a private zero-byte Azure blob
at /gaon-recovery/<target> with an expiring HTTPS read/write SAS restricted
to that single blob. Never share the blob across targets. Seed it immediately
before enabling. Every successful emergency submission refreshes it before
commit. Two failed writes roll back the submission with a retryable 503.
A storage outage can therefore block submissions. Remove the setting and
redeploy the API to restore unconditional SQL monitoring. Rehearse first.

After 30 quiet minutes, the timer continues checking the marker every minute.
A skipped tick means no wake signal, not a database health measurement.
Missing/invalid marker reads fall back to PostgreSQL. At :00 and :30 UTC
always check SQL and reconcile photo copies. Rotate before the last day of
credential validity, when unconditional polling resumes. Renewals while busy
keep monitoring alive. Confirm deployment and idle intervals separately.
