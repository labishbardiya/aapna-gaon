# Contributing to Aapno Gaon

People and AI agents use the same workflow. Start with [open issues](https://github.com/labishbardiya/aapno-gaon/issues) and finish with a pull request that another contributor can verify.

## 1. Pick one issue

Search open and closed issues and [pull requests](https://github.com/labishbardiya/aapno-gaon/pulls) before [opening a new issue](https://github.com/labishbardiya/aapno-gaon/issues/new/choose). Include the app version, steps, observed behavior, expected result and testable acceptance criteria. Mark anything found by inspection that still needs device confirmation.

- **priority: high** covers problems affecting alerts, complaint tracking or duplicate detection. Start here.
- **priority: medium** covers user-facing problems with a workaround.

Assign yourself or comment before starting. If someone is already working on it, coordinate on the issue. When two fixes touch the same screen or API, link them, agree on merge order and open draft PRs early.

## 2. Reproduce it on a branch

Start from the latest main with a clean working tree. Preserve any existing work. Replace the example number and name with your issue.

```sh
git fetch origin
git switch -c fix/42-issue-alerts origin/main
```

Follow the issue steps before editing. Record the result. If you cannot reproduce it, document the device, app version and setup you tried. Keep changes focused on the issue and add a regression test that fails before the fix when practical.

## 3. Verify every acceptance criterion

| Area | What to check |
| --- | --- |
| API and database | From the repository root, run `npm ci` and `npm test` with Node 24, PostgreSQL 17 tools, Bash and OpenSSL. The tests create a temporary database. |
| Push notifications | Use the mocked sender in the local tests. Check which installations should receive the update and whether a retry sends it twice. |
| Flutter | Follow the [local testing guide](mobile/README.md). In `mobile/`, run `flutter pub get` and `flutter analyze`. Run relevant widget tests and repeat the issue steps in Hindi and English on a device or emulator. |
| Shared workflows | Use separate test installations for the reporter, supporter and admin. Verify what each sees, including after refresh. |

Use fictional data. Never submit test blood requests to the shared pilot or send alerts to real subscribers. Remove credentials, private photos, phone numbers, precise landmarks and installation keys from logs, screenshots and public discussions.

## 4. Submit and review

Use the [PR template](.github/pull_request_template.md). Replace the example with a real closing reference such as `Closes #42`. Give each acceptance criterion a result and evidence. List skipped checks and explain why. GitHub CI checks the API and notification logic. Record mobile verification separately.

Ask the other contributor to repeat the steps and review the diff. Resolve feedback and check CI before squash merging. GitHub closes the linked issue when the PR lands on main. Delete the merged branch and open separate issues for unrelated findings.
