# Release checks

The hosted Flutter app calls a Vercel gateway and a Node API. Each deployment has a dedicated PostgreSQL database. The production session adapter uses the hosted password store. The alternative Supabase adapter validates bearer tokens against the provider and checks local expiry and staff membership.

These checks cover selected [OWASP ASVS](https://asvs.owasp.org/) controls. They do not establish full ASVS conformance.

| Control area | Evidence and scope |
| --- | --- |
| Authentication and sessions | `admin-test.sh` exercises rotation, session expiry and revocation. `mobile/server/test.mjs` uses a synthetic identity provider. |
| Authorization | The API requires a verified administrator for privileged actions. The tenant drill checks swapped databases and routing. The admin drill checks grants and row security under a client role. |
| Data protection | The backend owns the application tables and bypasses RLS. The API enforces resident access. Client database roles get no schema grants or row policies. Test each new table and each new action. |
| Files | The storage adapter requires private buckets. The image audit verifies stored bytes against the retained copy. |
| API and configuration | Fixed Schemathesis examples check initialization and signed-out access. ZAP passively observes a loopback response. Semgrep checks logging policy. Checkov covers workflows. CodeQL results require review in GitHub Security. |
| Dependencies | Gitleaks checks reachable history. Two exceptions identify a retired storage key by exact fingerprint. Trivy builds a temporary CycloneDX inventory. OSV checks npm and Flutter lockfiles. |

## Before signing a release

Review the PR checks, new code scanning alerts and operational drills. Use `mobile/hosted/ops/stage-release.sh` on the trusted signing host. It requires the staging smoke test before building. Keep stage credentials out of PR jobs.

Run `bash mobile/pilot.sh load` only with synthetic data. The PR job models the hosted two-connection pool. Require zero errors and p95 at most 1.5 seconds at baseline, 150 clients, recovery and 3,000 arrivals over one minute. Inspect larger instantaneous and ramped bursts separately. The fixture excludes cloud networking, cold starts and actual push delivery.

## Remaining privacy boundaries

A resident installation key acts as a bearer credential. Possession of an exact copy is indistinguishable from the original device. Never log it. A village deployment protects its own data, but public actions are accessible without resident authentication. Row policies cannot hide fields intentionally returned by those actions. Review the voter lookup disclosure before wider distribution. Keep personal data, roll files and OCR output out of Git and CI.
