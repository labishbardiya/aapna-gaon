# Synthetic API load

Run `bash mobile/pilot.sh load` from the repository root. Set GAON_SOAK=1 for
an additional four hours of 50-client bursts ten seconds apart. The temporary
Postgres cluster listens only on a private socket. The Node client and server
share a process. No live FCM traffic is sent. Requests mix feed, personal
activity, blood board, notices and duplicate matching over 3,105 fictional
reports. The send test constructs 600 conditions for 3,000 destinations.

Local baseline on macOS with a six-connection pool, December 19

| Clients | Arrival | HTTP 200 / attempts | p95 ms including failures |
| --- | --- | --- | --- |
| 50 | simultaneous | 100 / 100 | 166 |
| 150 | simultaneous | 300 / 300 | 343 |
| 500 | simultaneous | 560 / 1000 | 589 |
| 1000 | simultaneous | 824 / 2000 | 839 |
| 50 | recovery | 100 / 100 | 120 |
| 500 | 25 per 20 ms | 1500 / 1500 | 989 |
| 1000 | 25 per 20 ms | 3000 / 3000 | 1948 |
| 50 | recovery | 150 / 150 | 124 |

All failed requests reported ECONNRESET. The host listen backlog cap was 128.
That may explain the difference between bursts and staggered arrivals. Test
from a separate client against isolated staging before sizing production.
Observed throughput with ramped arrivals plateaued around 500 requests per
second. RSS includes the generator. Rates include failed attempts. This
exercise excludes real notification delivery, uploads and WAN latency.

## Follow-up measurements

The four-hour run after the baseline above completed 1,421 bursts with
71,050 HTTP 200 responses and no errors. Median burst p95 was 123 ms,
worst burst p95 was 781 ms and peak sampled RSS was 422 MiB. These
statistics cover only the 50-client soak. The initial burst failures are
included separately in the table above.

A later local run at a03bbbe used the hosted pool cap of two connections
in a disposable copy. The immediate 500 and 1,000 client bursts reset
440/1,000 and 1,178/2,000 requests on this Mac. All 4,500 staggered requests
succeeded, with p95 of 89 and 149 ms respectively. Both 50-client recovery
runs succeeded at p95 of 36 and 33 ms, against a baseline of 75 ms. Peak
sampled RSS was 323 MiB and the highest sampled CPU use was 1.68 cores.
Results depend on the host. A staggered client count does not imply that
all clients had requests in flight together.

On pull requests, inspect the operational drills job for Linux measurements
with the same pool cap. CI requires both recovery samples to complete
without errors. Review each burst separately for errors and p95 above
1,500 ms. A passing recovery check alone cannot establish production capacity.
