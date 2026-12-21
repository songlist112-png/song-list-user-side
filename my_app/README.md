# Song List

Flutter song-board application backed by Supabase.

## Policy workflow checker

From this app directory, run `dart tool/check_workflows.dart`. From the workspace
root, `dart output/play-policy/check_workflows.dart` remains supported. The YAML
validator lives inside the Flutter package so editor dependency resolution works;
checks return a failure exit code even when Dart assertions are disabled.

Missing Play product IDs intentionally leave Android purchases unavailable.
After products exist, configure matching IDs in app/backend, deploy and test
verification, then rebuild. Product IDs alone do not establish live billing readiness.

## Local configuration

Copy `dart_defines.example.json` to `dart_defines.local.json`, then replace
the placeholders with public client configuration:

```powershell
Copy-Item dart_defines.example.json dart_defines.local.json
flutter run --dart-define-from-file=dart_defines.local.json
```

If you still have the legacy `.env`, generate the safe local file without
copying its server secrets:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass `
  -File .\tool\create_local_config.ps1
```

Running plain `flutter run` without these values shows a configuration screen
instead of starting the application.

Only browser/mobile-safe values belong in this file. Never add database
passwords, OAuth client secrets, service-role keys, or other server secrets.
Set `SUBSCRIPTION_PORTAL_URL` for non-Android subscription management only.
Android uses Google Play Billing; configure `PLAY_SUBSCRIPTION_PRODUCT_IDS`
with active Play subscription IDs and deploy the verification backend before
enabling purchases. See [PLAY_RELEASE_CHECKLIST.md](PLAY_RELEASE_CHECKLIST.md)
for backend secrets, migration, policy pages, deletion fulfillment and release gates.

VS Code's `Song List (local)` launch configuration supplies this file
automatically. Use the same option for other run and build commands.

### Google Play Billing: local and Play builds

Both builds use the same Google Play products and authenticated `play-billing`
backend. There is no client-side switch that grants test subscriptions. Real
Google Play checkout requires Android with Google Play Store; Windows and web
cannot exercise it.

For local testing:

1. In Play Console, add the purchasing Google account under **License testing**.
   Track testers and license testers are separate settings. The package must be
   registered as `com.takas.songlistapp`, with active subscription base plans.
2. Configure `dart_defines.local.json` with the matching product IDs and backend.
   Register the debug signing SHA-1 for Google sign-in as described below.
3. Connect an Android device with USB debugging enabled, then run from `my_app`:

   ```powershell
   flutter run -d <device-id> --dart-define-from-file=dart_defines.local.json
   ```

4. Sign in, open **Plans & Billing**, and start checkout. Confirm the Google Play
   sheet identifies a test purchase and offers a test payment method before
   completing it. Verify access refreshes, then restart and restore purchases.
   Test cancellation and declined/pending payments without granting access.

License testers can exercise sideloaded debug builds with the registered package
name. If Android rejects installation because a Play-installed build uses a
different signing certificate, preserve/sync local data before switching builds;
do not automatically uninstall or clear app data.

For Play distribution testing, build the signed release bundle:

```powershell
flutter build appbundle --release --dart-define-from-file=dart_defines.local.json --build-number=<unused-version-code>
```

Upload it to an internal or closed testing track, opt in with the tester account,
and install through Google Play. Register the Play App Signing SHA-1 for Google
sign-in and repeat checkout, restart, and restore checks. Passing this track does
not publish production. Production requires Play Console access and release
approval; license testers can also use test payment methods on production builds.
Accounts outside license testing can incur real charges. Never treat a local
build or passing mock tests as proof of end-to-end billing.

Android builds use Gradle 9.5.0, Android Gradle Plugin 9.1.1, and Kotlin 2.4.20
with Java 17. Android Gradle Plugin 9.1.1 meets Flutter 3.50.1's minimum without
the newer plugin's lint/Java runtime incompatibility. Run the documented
validation/release gates before upload.

### Android Google sign-in

The Android OAuth registration and `GOOGLE_AUTH_WEB_CLIENT_ID` must belong
to the same Google Cloud project. Song List uses project
`analog-hull-502620-h5` (number `215650090045`). Register package
`com.takas.songlistapp` separately for each signing certificate:

- Debug SHA-1: `81:25:9D:CC:D3:7E:2C:6E:87:7E:EF:21:9C:09:76:EC:8E:63:DF:06`
- Local release SHA-1: `51:DB:86:95:41:F0:59:CD:1D:A3:50:A3:CF:D0:CB:91:0A:8A:EB:A1`
- Google Play installs: use the Play App Signing SHA-1 from Play Console.

Use the existing Supabase web client
`215650090045-8pqbub8qv0q1h653fiv66l59lqe8jk9k.apps.googleusercontent.com`
as `GOOGLE_AUTH_WEB_CLIENT_ID` and include it among the accepted client IDs
in the target Supabase project's Google provider settings. Keep existing
accepted IDs when adding it. Rebuild the app after changing Dart defines.
Native sign-in does not use `GOOGLE_AUTH_ANDROID_CLIENT_ID` to select its
Android registration; Google matches the installed package and certificate.

### Live Google login test

Connect an unlocked Android device, then run:

```powershell
flutter test integration_test/google_sign_in_test.dart -d <device-id> --dart-define-from-file=dart_defines.local.json
```

Select a Google account on the device when prompted. This test uses real
Google authentication and the configured Supabase project, asserts that a
session and user are returned, and signs out only its own test session.
It can create a real Supabase user on that account's first login. Tokens
and account details are not printed. Run the app normally afterward to
replace the test entry point with the application.

## Offline synchronization

The mobile client uses incremental offline-first synchronization:

- A new account receives boards and columns first, then songs in resumable
  500-record pages. Each page is committed with one bulk Isar transaction so
  the authenticated setup screen can show the real server-backed song count
  from 0–100%. The library opens after every page is available offline, and
  interrupted progress resumes from the last committed page.
- Existing accounts request only rows changed or deleted after their last
  successful server watermark. Pagination uses the stable
  `(updated_at, id)` cursor instead of offsets.
- Sync metadata stores a cache contract version and an in-progress cursor. A
  cache-version bump safely starts a new initial pull without deleting pending
  local mutations.
- Attachment metadata is synchronized with each song. File bytes are only
  downloaded when the user opens an attachment.

Deploy `supabase/migrations/20260819000000_incremental_batched_sync.sql`
before releasing a client that uses this protocol. The migration adds the
secure pull RPCs, cursor indexes, tombstone ownership, and relationship
triggers required for complete incremental updates.

Regular users can add columns and manage their own songs inside personal boards.
Open **Board settings** to see available artists and labels, including entries
from the admin catalog. Apply
`supabase/migrations/20261127070000_allow_owned_private_song_management.sql`
before releasing the client with personal song editing.
