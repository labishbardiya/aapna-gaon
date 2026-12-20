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
