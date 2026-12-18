# Working on Aapno Gaon

## Before you start

Search [open issues](https://github.com/labishbardiya/aapno-gaon/issues) and [pull requests](https://github.com/labishbardiya/aapno-gaon/pulls) for the same work. Open an issue for each bug or improvement. Agree on how to verify it, then assign yourself or leave a comment claiming it.

If two changes touch the same screen or API, link the issues and agree on merge order. Open a draft PR early so the other person can see which files are changing.

## Make the change

Start a separate branch from the latest main for each issue. For example, for issue #42 run

```sh
git fetch origin
git switch -c fix/42-issue-alerts origin/main
```

Keep the PR focused on the issue. Run `npm ci` and `npm test` from the repository root for API and notification checks. For app changes, follow the [mobile testing guide](mobile/README.md) and record the device, language and result. Use fictional data. Never test blood alerts on the shared pilot.

## Review and merge

Put `Closes #42` in the PR description using the actual issue number. Add steps the other person can repeat. Keep credentials, private reports and identifying details out of logs and screenshots.

Ask the other person to review. Check the acceptance criteria and CI results together. Squash and merge after review, then delete the merged branch. GitHub closes the linked issue when the PR lands on main.
