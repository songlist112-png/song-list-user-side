# Google Play code recheck — 18 November 2026

## Completion Status

Code fixes and the local policy-focused audit are complete. Google Play Billing intentionally remains pending without real product IDs and server configuration. This is not a guarantee of Google approval or permission to skip Console review. No production database, bucket settings, billing configuration, declaration, hosting or release was changed.

This report supersedes the corresponding local-check limitations in the 17 November report. Historical bundle hashes and test totals there describe the earlier run.

## Summary

Fixed the reported workflow checker redlines, added pending-billing readiness coverage, and corrected account-isolation, stale-billing and existing-bucket privacy risks found during the audit. Actual purchase processing still requires configured products, deployed verification and license-tester validation.

## Files Modified

- Checker: `tool/check_workflows.dart`, `../output/play-policy/check_workflows.dart`, `test/tool/check_workflows_test.dart`, YAML dev dependency/lock, both Android CI workflows and README.
- Billing: remote data source, Isar subscription repository, entitlement model, gate provider, plans page and Play billing provider; controller, gate and HTTP/Isar integration tests.
- Sync isolation: `lib/core/services/sync_service.dart`, new `sync_session.dart`, `board_sync_cache.dart`, song remote data source, support/settings sync coordinators and related tests.
- Storage: forward migration `20261118000000_enforce_existing_attachment_bucket_privacy.sql` and `supabase/tests/attachment_bucket_configuration.sql`.
- Contact/docs: configuration example now matches current app/public `songlist112@gmail.com`; legal contact consistency regression and release checklist updated. Existing public policy edits were preserved.

## Changes Made

### Workflow checker

The old Dart script lived outside `my_app`, so the editor could not resolve `package:yaml`. Its runtime assertions also disappeared when assertions were disabled. The YAML validator now lives inside the Flutter package and uses explicit errors. The original output script is a standard-library-only launcher with paths resolved from the script location, so it remains runnable from other working directories. `yaml` was already installed; it is now an explicit dev dependency, with no runtime dependency added for the checker. CI runs the same validator.

Run from workspace root: `dart output/play-policy/check_workflows.dart`.

Run from `my_app`: `dart tool/check_workflows.dart`.

### Billing readiness

- Missing product IDs keep purchasing disabled, with a clear pending-availability message and a safe diagnostic naming the missing public configuration key. No guessed IDs, fake purchases or Android Stripe fallback were added.
- Tests using actual plugin-shaped subscription details prove configured IDs can load the localized store price/period and initiate a SHA-256 account-bound purchase. Initiating payment cannot unlock access; server verification remains required.
- Stale expired cache cannot authorize another purchase. Fresh website/trial validation also cannot authorize a purchase if Play reconciliation failed. Purchase eligibility is separate from content access, so valid website/trial access remains usable during a Play service failure.
- Live billing proof is not persisted as cached purchase permission. Tests exercise real local HTTP, Isar and gate behavior for website trial/expired/active status with both failed and successful Play reconciliation.

### Account isolation

The original synchronization captured one user ID but later requests used mutable global authentication. Switching A to B could associate B's response with A's cache or send A's pending content under B's credentials. Each synchronization now uses a short-lived client bound to the captured bearer token, checks current identity at request/response boundaries, guards cache transactions, and preserves pending writes on an account change. Same-account token refresh remains supported.

An HTTP write already sent as A may finish as A; it never acquires B's credentials. This is not a claim that already-authorized remote writes can be canceled retroactively.

### Attachment privacy

The older bucket migration used `ON CONFLICT DO NOTHING`, leaving pre-existing public buckets public. The new forward migration explicitly enforces private access and the existing 50 MB/MIME limits. It does not remove files, alter ownership or update unrelated buckets. Anonymous public URLs intentionally stop being valid access paths after deployment; verify authorized downloads and any legacy data in staging.

## Validation Checklist

- Passed: full Flutter regression suite, **195 tests**.
- Passed: Flutter analyzer, no issues.
- Passed: Dart formatting check across app, tests and tooling, 180 files with zero pending formatting changes.
- Passed: standalone output-checker analysis and execution without `--packages` or `--enable-asserts`; both Android workflows validate.
- Passed: **10 backend verification tests**.
- Passed: native PostgreSQL 17 fixture tests for Play token ownership, stale-verification ordering, service-only writes, website entitlement preservation, deletion-request permissions/idempotency and private-bucket correction/reapplication. Legacy bucket failure was reproduced before applying the fix.
- The PostgreSQL fixture uses minimal Auth/Storage schema prerequisites, not a full hosted Supabase environment. Its temporary cluster was stopped and loopback port verified closed; generated data files were removed, while SQL fixtures/results remain in `../output/play-policy/postgres-validation/`.
- Passed: fresh reviewer check of checker, storage, sync isolation and purchase-verification changes after findings were fixed.
- Passed: sequential signed Android AAB build (65.8 MB) and bundletool validation. Decoded manifest confirms `com.takas.songlistapp`, version code 10, target SDK 36, Google Play Billing permission and no broad media/storage permissions. Existing upload signing certificate matches. This is a validation-only build with no real Play product configuration; choose a fresh uploaded-release version code later.
- Latest AAB SHA-256: `0834C8EF06FDB9CC7714BA4E5779FA40A5B8AEE229E29CE5A710FE9DBC87CDA5`. Build/manifest evidence: `../output/play-policy/android-build.log` and `manifest-audit.json`.
- Not performed: live Play purchase/refund/renewal tests, production migration/RLS/storage verification, actual hosted deletion fulfillment, public URL deployment, whole-repository vulnerability certification, or Console submission/approval.

## Quality Review

Preserved existing architecture, package/signing identity and unrelated dirty work. New tests cover the original editor failure and meaningful negative paths rather than hiding errors or disabling security. Captured-session clients are disposed after each run; existing batching and error handling remain.

## Security Review

Private synchronization no longer borrows another account's credentials. Queue acknowledgements and cached content writes reject stale runs. Purchase eligibility requires current verification instead of stale cache or failed Play reconciliation. The storage fix is a staged migration until deployed; current production bucket privacy was not inspected.

## Performance Review

Checker dependency is development-only. Sync adds one scoped client per run and constant-time identity checks while retaining batching. No additional app polling or unbounded reads were introduced. Live service latency/load was not measured.

## Remaining Work

- Configure matching active Play product IDs in app and backend; deploy billing migration/function with server-only credentials, then rebuild and test actual license-tester purchases. Product ID alone is insufficient.
- Apply and verify storage correction in staging before production. Confirm anonymous access fails and authorized attachments remain usable.
- Host privacy/deletion pages, monitor the published contact and fulfill requests within the published target; verify a disposable-account deletion.
- Correct factual Console declarations/account type and review copyright rights, Data safety, reviewer access and pre-launch results. The previously observed organization-account rejection was not rechecked through Console in this code task.
- Use a new release version code above uploaded codes before resubmitting. Local validation does not establish Google acceptance.

## Next Recommended Task

Follow `PLAY_RELEASE_CHECKLIST.md` for staging deployment and Console setup once the real subscription product IDs are available. Keep purchasing disabled until verification and live tests succeed.
