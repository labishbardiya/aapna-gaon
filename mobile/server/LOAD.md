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
