# Aapna Gaon · अपना गाँव

[Download Aapna Gaon (listed as Gaon Preview) v0.3.5 for Android](https://github.com/labishbardiya/aapna-gaon/releases/download/v0.3.5/Gaon-Preview-0.3.5.apk) · [Release notes](https://github.com/labishbardiya/aapna-gaon/releases/latest)

Residents can report a problem without signing in. As they type, the app suggests similar complaints. Tapping **I have the same issue** adds support and follows the complaint. The reporter and supporters can track updates under **My issues** on the same device.

Admins review reports, choose which photos and landmarks can be shared, and post progress and resolutions. The app opens in Hindi and can switch to English.

## Android pilot

The APK runs on ARM64 devices with Android 9 or newer. Install over the previous preview to keep your local history. Allow notifications and open the app online to subscribe.

The pilot uses a shared server. **Do not submit test blood requests.** They appear immediately in the village feed and can alert real subscribers. Use the local setup for testing.

## Development

- [Flutter app and local testing](mobile/README.md) covers Android and iOS builds, sample data and the admin workflow.
- [Hosted pilot](mobile/hosted/README.md) covers the gateway, protected API, admin access and push notifications.
- [Database migrations](supabase/migrations) run in filename order. The local API uses the `mysociety` schema. The hosted pilot builds a separate `gaon_trial_01` schema.

With Node 24, PostgreSQL 17 tools, Bash and OpenSSL installed, run these commands from the repository root as a non-root user.

```sh
npm ci
npm test
```

The tests use a temporary PostgreSQL cluster and simulated notification delivery. Run `bash mobile/pilot.sh` to start the local API with fictional reports and a temporary admin password.

## Contributing

[Open an issue](https://github.com/labishbardiya/aapna-gaon/issues/new/choose) to claim a bug or propose a change. Follow the [branch, testing and review workflow](CONTRIBUTING.md) to link your pull request to the issue.
