# Google Play policy remediation — 17 November 2026

Latest code/privacy recheck and updated validation: [PLAY_POLICY_RECHECK.md](PLAY_POLICY_RECHECK.md), 18 November 2026. Test totals and artifact hashes below describe the earlier run.

## Completion Status

Source changes implemented and locally validated. **Release remains partially complete. Do not resubmit this validation bundle yet.** The observed organization-account rejection still needs correct Console declarations/account handling. Local configuration has no Play product IDs, and no production migrations, functions, policy hosting, purchases or Console changes were performed.

## Summary

Android no longer opens external subscription checkout from the paywall or Plans & Billing page. It uses Google Play product data, purchase and restore flows, account-bound server verification and server acknowledgement. Existing separately purchased access is preserved. Account/legal actions remain reachable when access expires or initial synchronization fails.

## Files Modified

Task changes are grouped below; pre-existing uncommitted edits were preserved.

- App/config: `lib/app/app.dart`, `lib/app/router/app_router.dart`, `lib/core/constants/env.dart`, `dart_defines.example.json`, `pubspec.yaml`, `pubspec.lock`, generated macOS plugin registrant.
- Billing: new `lib/features/subscription/data/play_billing_plan.dart`, new `presentation/providers/play_billing_provider.dart`, new `presentation/widgets/play_billing_actions.dart`; updated subscription remote data source, plans page and paywall modal.
- Account/legal: new `lib/features/account/presentation/pages/account_deletion_page.dart`; settings, initial sync and legal pages; public `public/policies/index.html`.
- Backend: `supabase/functions/play-billing/{index.ts,google_api.ts,verification.ts,verification_test.ts,handler_test.ts}`, migration `20261117000000_play_billing_and_account_requests.sql`, rollback-only `supabase/tests/play_billing.sql`.
- CI/docs: both Android workflows, README, `PLAY_RELEASE_CHECKLIST.md`, this report. Approved design/plan remain in the existing ignored `docs/superpowers/` directory.
- Tests: router, account deletion, legal copy, Play product periods/controller/actions, existing plans/paywall/badge and initial-sync tests.
- Local evidence: `../output/play-policy/base-manifest.xml`, `manifest-audit.json`, and workflow YAML self-check. Validation AAB: `build/app/outputs/bundle/release/app-release.aab`.

## Changes Made

Root causes in code were unguarded external payment links for digital access, placeholder policy text, no account-deletion request flow, and account/billing screens hidden by content gates. Android CI also omitted required public configuration, referenced the wrong package and wrote Play credentials to a different location than its upload step read.

The separate Console rejection says the declared category/features require an organization account. Billing changes do not clear that rejection by themselves.

- Added official Flutter purchase integration. Only configured regular auto-renewing base plans are offered, with store-provided localized prices and explicit renewal/cancellation disclosure. No guessed product IDs/prices or Android Stripe fallback.
- Purchases are SHA-256 bound to the signed-in account. Verification calls Google for the fixed real package, checks allowed product/account/state/expiry, persists ownership atomically and acknowledges on the server. Pending, held and expired purchases cannot grant access. Canceled subscriptions retain paid-through access.
- Startup/resume restore recovers interrupted purchases. Duplicate callbacks are deduplicated. Purchase actions remain disabled until existing access is resolved, preventing accidental duplicate billing during verification.
- Added server-only `play_subscriptions` and owner-scoped, idempotent `account_deletion_requests`. Website `subscriptions` remain independent; existing entitlement response contract is preserved. No production DB was touched.
- Added confirmed deletion requests that accurately say data has not yet been deleted. Supplied public privacy/deletion resource and an explicit operator fulfillment procedure. Default operator/contact is Anthony Crausus / anthonycrausus.dev@gmail.com, with a 30-day fulfillment target chosen under delegated judgment. Monitoring and fulfillment must be operational before release.
- Added privacy, account and billing links during initial-sync failure and expired access. Corrected Android workflows, validated public configuration allowlist, quoted manual version inputs and added Flutter/backend test gates.

## Validation Checklist

| Check | Actual result |
| --- | --- |
| `flutter analyze --no-pub` | Passed, no issues |
| `flutter test --no-pub` | Passed, **174 tests** |
| `dart format --output=none --set-exit-if-changed lib test` | Passed, 174 files checked, 0 changes |
| Node tests: `node --experimental-strip-types --test supabase/functions/play-billing/verification_test.ts supabase/functions/play-billing/handler_test.ts` | Passed, **10 tests** |
| Strict TypeScript 5.9.3 check of all production backend modules | Passed using temporary declarations for the small Deno env/serve surface |
| Node TypeScript syntax checks for handler/Google API module | Passed |
| Android internal/production YAML parse and package/config/test wiring assertions | Passed |
| Signed `flutter build appbundle --no-pub --release --dart-define-from-file=dart_defines.local.json` | Passed, about 65.8 MB |
| `bundletool 1.18.3 validate` | Passed |
| Decoded final AAB manifest | Package `com.takas.songlistapp`, code **10**, target **36**, Play Billing permission present, broad media/storage permissions absent |
| Signature | `jarsigner` verified; keytool SHA-1 matches existing upload certificate `51:DB:86:95:41:F0:59:CD:1D:A3:50:A3:CF:D0:CB:91:0A:8A:EB:A1` |
| Final diff whitespace | Passed |
| Fresh code review | Three important findings fixed; follow-up found no remaining important issues introduced by fixes |
| SQL migration/RLS integration against a DB | **Not run**: no local disposable PostgreSQL/Supabase runtime available. Runnable staging assertions supplied |
| Native Deno check/deployment | **Not run**: downloaded native runtime could not execute on host; strict TypeScript and mocked handler runtime checks passed |
| Live Play test purchase, Google API credentials, live auth, deletion fulfillment, hosted pages, Console declarations | **Not verified** |

AAB SHA-256: `9B54C1B40A38720C7061E84396932F74FA6E16B0FAA5F8147674D036F61E9210`.

## Quality Review

Reused Riverpod, Supabase, routing, entitlement and existing non-Android portal patterns. Added only official purchase packages plus a direct dependency on already-installed crypto. Preserved existing package/signing identity and unrelated auth/build work. Regression tests cover payment states, wrong-account verification, redacted failures, duplicates, interrupted purchase recovery, unresolved-access purchase blocking, deletion confirmation/errors, first-sync access and legal placeholders. Narrow-layout tests cover plans and initial sync; no new physical-device UI test was performed.

## Security Review

Purchase credentials are server-only; clients cannot write or read token records. Auth is validated before billing work. Token ownership is enforced transactionally, and stale verification cannot overwrite a more recent record. Errors/logs omit credentials and purchase tokens. Deletion request identity comes from `auth.uid()`, not supplied user IDs. Backend/RLS and external provider controls must still be verified after staging deployment. No formal security-compliance certification or whole-repo vulnerability scan is claimed.

## Performance Review

Verification uses network timeouts and bounded token reconciliation (latest 20 per account), with indexed per-user token lookups. Fresh Play access requires server verification within 3 minutes, plus existing offline grace of up to 3 minutes. Google API outages can eventually deny access; this is intentional fail-closed behavior. Infrastructure rate limits, notification-driven/scheduled reconciliation and live load behavior remain deployment concerns.

## Remaining Work

1. Resolve actual organization/category declaration rejection in Console, using accurate features and account type.
2. Create active Play products/base plans; configure matching public IDs and server secrets. Current local config leaves Android purchasing unavailable.
3. Test migration/RLS on staging, deploy verification, establish monitoring/rate limits and verify Google API access. Preserve purchase records during rollback; disable new purchases and use an audited forward migration rather than dropping payment evidence.
4. Host and verify anonymous privacy/deletion URLs. Confirm operator identity/contact, retention rules and daily deletion-request monitoring; complete a real test fulfillment on a disposable account before promising the workflow publicly.
5. Test internal-track purchases, pending recovery, renewal/cancel/refund/restore and original-provider access on a physical Play-installed build. Confirm Play signing OAuth setup and reviewer access.
6. Confirm catalog copyright permissions, Data safety, app access, target audience, content rating and relevant permission declarations. Review Gradle warnings about older plugins applying KGP before a future Flutter upgrade; no unrelated plugin upgrades were attempted.
7. Set CI public configuration, select a version code greater than already uploaded codes, rebuild with actual IDs and resubmit only after gates pass. Validation build code 10 is not an assertion that Play will accept that version code.

## Next Recommended Task

Configure and deploy the staging Play verification setup, then run an internal-track license-tester purchase before preparing the resubmission. Follow `PLAY_RELEASE_CHECKLIST.md`.

## Rulings and deferred limits

- Worked in the existing dirty checkout; preserved prior changes and made no commits, branch switches, pushes or deployments. Review this task's files separately from earlier auth/signing edits.
- Used direct Google verification and the existing entitlement RPC rather than introducing a paid billing intermediary. Server credentials and operational setup are required.
- Kept deletion as an honest durable request with documented fulfillment, as approved. A monitored operator workflow is a release requirement; requests alone do not erase data.
- Deferred introductory/prepaid/installment billing, more than 20 historical-token reconciliation, faster notification-based revocation and broad unrelated dependency upgrades. Limits are explicit in code/checklist.
