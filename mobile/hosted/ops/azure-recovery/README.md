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
