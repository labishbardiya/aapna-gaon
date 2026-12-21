# Capacity decision for 5,000 residents

Reviewed 20 December 2026. Keep Flutter, signed GitHub releases, the Vercel gateway and PostgreSQL for the pilot. Keep staging asleep between rehearsals. Do not move resident data to a student account to obtain a temporary discount.

## Monthly planning model

One 3-minute foreground home visit per active person per day. Allow three to four combined reads depending on jitter, two functions per read and two configuration requests per visit. The timer makes 43,200 monitored calls and 43,200 upstream checks over 30 days when idle. These totals exclude searches, uploads, other projects, staging tests, retries and delivery bursts.

| Daily residents | Function invocations | CDN requests including configuration | Active CPU hours |
|---:|---:|---:|---:|
| 500 | 176,400–206,400 | 206,400–236,400 | 0.71–1.12 |
| 1,250 | 311,400–386,400 | 386,400–461,400 | 1.11–2.12 |
| 2,500 | 536,400–686,400 | 686,400–836,400 | 1.76–3.78 |
| 5,000 | 986,400–1,286,400 | 1,286,400–1,586,400 | 3.08–7.12 |

CPU assumes 0.45 hours of idle checks plus 21–40 ms per combined gateway/API pair. The low estimate draws on two pre-change six-hour windows. The high estimate models higher query work. Measure actual project billing after rollout. At 75% of any shared allowance, review capacity before expanding. A 46,888,637-byte APK downloaded 5,000 times moves 234.44 GB of distribution off Vercel. GitHub delivery still needs a request for the redirect.

The measured synthetic fixture produced a 15,261-byte initial response and 96-byte unchanged responses. At three calls per day, 5,000 daily residents receive 2.32 GB per month before headers or media. Conditional responses still read PostgreSQL. Measure database transfer separately. At 450,000 reads per month even 12 KB per read would exceed 5 GB before backups.

## Hosting choices

- [Neon](https://neon.com/docs/introduction/plans) Free allows 100 CU-hours per project. At 0.25 CU, continuous minute checks keep production active for about 180 CU-hours. A full month of Launch compute at that size costs about $19.08 plus storage and history. Check the integration scope before changing plans. A second always-on project would double compute. Treat the current free allocation as a launch blocker.
- [Vercel Hobby](https://vercel.com/docs/plans/hobby) has shared limits and personal use restrictions. [Pro](https://vercel.com/docs/plans/pro-plan) starts at $20 per month for one paid seat. Check CDN tier, transfer and additional usage. GitHub release assets have [separate bandwidth rules](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases).
- [Azure for Students](https://learn.microsoft.com/en-us/azure/education-hub/faq) supports eligible development and educational workloads. Keep using eligible development benefits for rehearsals. Verify ongoing hosting eligibility and remaining credits before relying on them. [Azure free services](https://learn.microsoft.com/en-us/azure/cost-management-billing/manage/create-free-services) are offer-specific. A general free-account PostgreSQL offer does not confirm this subscription has it.
- For a future Azure cutover, first verify the production subscription, region, PostgreSQL version, extensions, pooling, network transfer, object storage and backup retention. Restore into a private test database, compare checkpoints, test role isolation and latency. Freeze writes at cutover, copy the final delta, recheck receipts and only then route traffic. Keep the old service read-only until reconciliation. Rollback after new writes requires reconciling those writes first.

## Local development

The optional [Floci](https://floci.io/) workflow exercises the same object digest reader against loopback S3 with fictional bytes. It uses a pinned binary, no cloud login and no resident data. It does not test Neon permission enforcement, Azure identities or cloud availability. Continue running the private staging check before signing.

## 21 December evidence and decision

Two disposable PostgreSQL connections, 3,105 fictional reports, 5,000
installations opening over 25 seconds followed by 5,000 unchanged refreshes
over 25 seconds. Instrumented pg client socket bytes received, excluding
TLS and provider overhead. Both versions returned zero errors in these two
phases. This is a loopback experiment, not hosted load capacity.

| Mean bytes per request | Previous | Revision check |
|---|---:|---:|
| Initial SQL read | 8,214 | 8,381 |
| Unchanged SQL read | 8,214 | 202 |
| Unchanged HTTP body | 96 | 96 |

At one open and two unchanged reads per active resident per day, 30 days:

| Daily residents | Previous database GB | Revised database GB |
|---:|---:|---:|
| 500 | 0.370 | 0.132 |
| 1,250 | 0.924 | 0.329 |
| 2,500 | 1.848 | 0.659 |
| 5,000 | 3.696 | 1.318 |

If all three reads change, the last row rises to 3.771 GB. Add backups,
images, writes, searches, connection overhead and other users. Measure
provider egress before expanding. 10,000 installations at 25% daily use
follow the 2,500 row, plus double the app distribution of 5,000 installs.

The optional wake marker leaves the timer and two functions per minute in
place. Two half-hourly checks per hour could use about 30 CU-hours in a
completely idle month at 0.25 CU with five minutes to suspend. Daily
activity can still use 180 or more. At 500 residents opening uniformly
across 16 hours, nearly every five-minute interval contains traffic. Add
night reconciliation and even the minimum compute can exceed Free.
Verify sleep, failures and storage operations with real meters.

### Alternatives and switch criteria

- A local Miniflare 4.20260730.0 trial of the existing network tag code,
  JSON handling and a synthetic service binding passed 250 IPv4 and 250
  IPv6 calls. It does not measure billed CPU or implement identity,
  notification delivery or real routing. Before switching, validate trusted
  IP headers, bypass protection, private responses, emergency delivery and
  [Workers limits](https://developers.cloudflare.com/workers/platform/limits/).
  Moving only the gateway leaves API calls and the old APK hostname.
- [R2](https://developers.cloudflare.com/r2/pricing/) includes 10 GB-month
  of Standard storage. The existing reader checks Neon-specific host and
  bucket protections. Require a new private adapter, byte reconciliation,
  authorization tests and independent restore before moving images.
- [Supabase Free](https://supabase.com/pricing) offers 500 MB database and
  5 GB egress. Test restore, permissions, pooling, backup jobs and latency
  in isolation if compute becomes limiting. Keep the source for rollback.
- [Heroku Students](https://www.heroku.com/github-students/) advertises
  $13 monthly for 24 months. At a hypothetical $12 monthly eligible bill
  the first 12 and 24 months cost $0 after credits, then $144 annually.
  Verify account eligibility, region, overages, staging and long-term
  ownership. Do not budget unclaimed credits.
- Keep GitHub distribution. At the rates above, the existing paid fallback
  at 180 CU-hours plus one Pro seat is $468.96 for 12 or $937.92 for 24
  equal 30-day months before storage, backup, monitoring, extras and taxes.
  Retain current hosting while measuring. No free production guarantee.
