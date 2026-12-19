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
