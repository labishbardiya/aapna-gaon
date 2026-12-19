# Aapna Gaon mobile pilot

One Flutter app for phones and tablets. The server uses Node 24, PostgreSQL and the root npm dependencies.

## Test locally on Android

The [published preview](https://github.com/labishbardiya/aapna-gaon/releases/tag/v0.5.0) connects to the dedicated production service. For isolated testing use a development build configured for `http://127.0.0.1:3280/v1` with loopback HTTP enabled. Keep release builds HTTPS-only. Use fictional records.

To run manually from the repository root, install Node 24, PostgreSQL 17 client and server tools, OpenSSL and Android platform tools. Start a test emulator, then run

```sh
npm ci
ANDROID_SERIAL=emulator-5594 APK="$PWD/../Aapna-Gaon-pilot.apk" bash mobile/pilot.sh
```

Replace the serial and APK path as needed. Without those environment variables the script starts just the loopback services. The script uses a private PostgreSQL socket under a temporary directory. Its data resets on exit. The app cache and drafts persist until you clear the app data. To run API regressions against a fresh disposable cluster use `bash mobile/pilot.sh test`.

1. As a resident, open Report a problem. Choose Dhindha and Water. Type “Public tap water pressure is low”. The existing report appears after a short pause. Tap I have the same issue. The count rises once, and My issues shows the report.
2. Submit a different problem with a landmark. Its ticket is private until an admin approves it. Save the ticket for reference. My issues relies on this installation, so a ticket alone cannot unlock private data.
3. Open Village → Admin sign in. Use the temporary credentials printed in Terminal. Open a pending report and approve it. Start work, add a note and optionally a date. Resolve with a public note and a reviewed repair photo. A referral records the destination department locally. It does not dispatch a message to a government office.
4. Sign out. The original device can confirm or reopen the resolution. Admins can merge a duplicate by entering an approved open target ticket in the same village and category. Tap the ticket in Details to select and copy it.
5. Use Announcements for water and electricity updates. Schemes, localities, offices, events and contacts have separate lists.
6. Test the board using fictional data. Sign in to approve a pending lost-and-found post or donor registration. Check that another installation sees reviewed items and donor group totals only. Consented blood requests publish immediately. Check that only the group, time and request ID are public. Keep names and phone numbers private. A volunteer can withdraw their own entry. Contact is mediated manually and requires renewed permission before disclosing a number.
7. Open Village → Voter & family slips. Add a fictional household slip or import the example below. Try Deepa or दीपा, switch to family mode and check the unofficial label on exports. Remove the slip after testing.

## Drafts and queued reports

After the first online connection, use Report to start a new draft or resume a saved one. Assisted reports stay separate from resident drafts. Photos stay with their own draft. Callback names and numbers are excluded from local drafts.

Choose **Queue for later** to set a report aside. Reconnecting never sends it. Open the queue on Home or My issues, choose a report and tap **Review and send**. The app checks for similar complaints again before asking for confirmation. Cancel to support a match, or confirm to file the report. Retrying an unchanged queued report uses the same submission key. Blood requests always require an online connection.

## Updates and local testing

The bell keeps the latest 50 updates on this installation. Opening the bell marks displayed entries as read. Clear history removes them. New complaint alerts follow the selected language. Older text-only alerts remain in their original language. Blood requests leave active lists after 24 hours or earlier if withdrawn or closed.

Run `flutter pub get` and `flutter test` from `mobile/` with Flutter 3.50.3. The tests use a temporary directory and fake API responses. From the repository root run `npm test` for the PostgreSQL API and mocked push checks.

## Build for staging

Use Flutter 3.50.3 with Dart 3.14.3, JDK 17 and the Flutter-compatible Android SDK. iOS requires macOS with full Xcode. The repository contains the Android and iOS host projects. The native bridges handle dictation, image selection, downsampling, private storage paths and notification links. Review signing credentials and bundle IDs before distribution. The Gradle release template uses a debug signing key for development.

```sh
cd mobile
flutter pub get
flutter build apk --target-platform android-arm64 --dart-define=API_URL=https://YOUR-STAGING-HOST/v1
flutter build ios --no-codesign --dart-define=API_URL=https://YOUR-STAGING-HOST/v1
```

For a persistent environment, use an isolated PostgreSQL database, apply every file in `supabase/migrations` in order, configure active wards, and add the real Supabase administrator UID to `mysociety.staff_members` with `is_admin=true`. Set DATABASE_URL, a stable random RECEIPT_SECRET of at least 32 bytes, SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY on the server only. Start `node mobile/server/main.mjs` from the repository root. Terminate TLS at a reverse proxy, restrict request sizes and apply edge abuse controls. Never run pilot-auth or the demo seed on staging or production. Preserve the secret across restarts and restores. Back up and restore-test the database before a pilot with real residents.

## Boundaries to validate before launch

- No resident sign-in or OTP. The installation secret is a private bearer credential stored in app-private files. The server stores a keyed hash. Reinstalling, clearing data or changing phones loses access. Shared devices share history. Counts measure installations plus the original report, not verified people. Test abuse controls and rate limits for shared networks. Never log request bodies, installation keys or authorization headers.
- Descriptions go to the matching endpoint as residents type. Matches use approved open descriptions from the same village and category, with Hindi, English and Hinglish vocabulary. No private landmarks or photos are returned to other devices. Matching considers up to 500 recent candidates, manual feed search up to 3,000 recent issues. This needs field calibration. Text masking cannot replace review.
- The first online connection loads villages. Drafts and the last public feed page work offline. Submission needs a connection and manual retry. Images are compressed and loaded on demand. In-app alerts check followed issues across all pages on launch, resume and once per minute while active. The hosted preview also supports [background alerts for blood requests and issue activity](hosted/README.md). Delivery is best effort. Speech recognition may use the device provider's network service.
- Overview statistics use approved complaints. Admins can publish a safe landmark and an opted-in, reviewed photo. Callback details stay in the authenticated queue. Verify retention requirements before accepting anyone’s personal information.
- Before wider deployment, verify real Supabase sign-in, signing, native voice and photos, tablet accessibility, iOS on hardware, revocation and retention, offline recovery, representative load and notification delivery. The local test APK was built using the Flutter AOT compiler and Android SDK tools. The standard Gradle and Xcode builds are separate verification steps.

### Household slip import

Paste a JSON array under **Import JSON**. Example with fictional data

```json
[{"name":"दीपा","relative":"मोहन","age":36,"sex":"F","ward":1,"house":"11","serial":1}]
```

Use only your household's verified entries from the Dhindha 2026 roll. Each entry requires all fields shown. Optional `en` provides an English spelling. Use age 18–150, sex F/M/O, ward 1–9 and positive serial numbers. The ward and serial pair must be unique. The app derives polling stations from the ward, groups family members by ward and house, and saves up to 32 slips in device secure storage. Anyone using the unlocked app can view them. Remove each slip before handing over a device. Exports and clipboard copies remain outside app control. The app does not verify identities or issue official slips.

### Dhindha voter lookup

Under Voter slip, open Search 2026 voter roll. Enter the full name in Hindi or Latin script, select the ward, then enter the house number as printed or choose the roll serial. Use the serial if the house is missing, nonnumeric or ambiguous. Check the printed name before saving. This is an unofficial reference for the 7 October 2026 roll. OCR and transliteration can miss or confuse names. The Rajasthan SEC link remains available for confirmation.

The API uses an indexed, keyed lookup and returns a cropped name line and serial only for a unique match. Ward and polling station details come from the app. These inputs narrow the search but do not authenticate a person. The service limits lookups by installation and network. Keep saved copies private.

Operators must keep source documents, extraction output and GAON_ROLL_KEY outside the repository and deployment directories. Run mobile/hosted/ops/import-roll.mjs locally with the protected database connection, matching key and private input path. The script rolls back unless passed --commit. It checks the dedicated production database identity and per-ward totals. A changed spelling algorithm or key requires reindexing. Never use production rolls for staging or tests.
