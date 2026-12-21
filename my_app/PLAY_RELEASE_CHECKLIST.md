# Google Play release gates

Code changes alone do not resolve the observed **Play Console Requirements / organization account** rejection. Do not resubmit until all applicable gates below have evidence.

## 1. Correct the Console rejection

Inspect App content declarations and store category. Song List is a music-library/organization app. Declare actual features accurately; do not classify ordinary subscription billing as providing financial services. Do not claim health, government, financial or VPN functions unless the app really provides them. If it does, follow Google's organization-account requirement. Review the rejection email before changing declarations or appealing.

## 2. Configure Google Play subscriptions

- Create active auto-renewing subscription products/base plans for `com.takas.songlistapp`; choose real pricing and regions in Console. The app loads actual localized prices and periods. This implementation intentionally supports regular recurring base plans, not introductory offers, prepaid or installment plans.
- Set public `PLAY_SUBSCRIPTION_PRODUCT_IDS` to the comma-separated product IDs, identically in app Dart defines and backend environment. Empty/missing IDs disable Android purchasing; no Stripe fallback is used.
- Enable Android Publisher API and grant a dedicated server service account only the Play permissions needed to read/manage subscriptions. Keep credentials in server secrets only.
- Set Supabase Edge Function secrets `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` and `PLAY_SUBSCRIPTION_PRODUCT_IDS`. Supabase supplies `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`; verify these are available to the function. Never put service-role keys or Google private keys in Dart defines.
- Test and apply migration `supabase/migrations/20261117000000_play_billing_and_account_requests.sql` in staging first, then deploy `play-billing` with authenticated invocation enabled. The handler also validates the bearer token through Supabase Auth.
- Apply `supabase/migrations/20261118000000_enforce_existing_attachment_bucket_privacy.sql` in staging before rollout. It corrects existing `attachments` bucket privacy, 50 MB limit and existing MIME allowlist without removing files or changing owners. Run `supabase/tests/attachment_bucket_configuration.sql` on disposable/staging data, then verify real anonymous reads fail and authorized downloads still work. Public attachment URLs are intentionally no longer anonymous access paths.
- New tables: `play_subscriptions` (server-only token ownership, product, expiry, active, verified timestamp) and `account_deletion_requests` (user UUID, timestamp). Existing `subscriptions` records remain independent. `validate_or_start_subscription()` combines existing website/trial and fresh Play access. The old implementation is retained as restricted `validate_or_start_website_subscription()`.
- `record_play_subscription()` is service-only. Do not add authenticated table-write grants. Execute `psql <staging-connection> -v ON_ERROR_STOP=1 -f supabase/tests/play_billing.sql` against disposable/staging data; fixtures roll back.
- Purchase tokens are verified against Google's package-specific API, allowlisted product and SHA-256 account binding. Server persists verified access and acknowledges purchases; Flutter deliberately does not send a second acknowledgement. Pending purchases cannot grant access.
- Every foreground subscription validation reconciles Google state. Play access must have verification within 3 minutes; existing offline grace adds up to 3 minutes. API failures eventually deny stale Play access. Test this behavior and cancellation/refunds. Add authenticated real-time developer notifications or scheduled server reconciliation before requiring faster/background revocation guarantees. Reconciliation currently checks at most the latest 20 tokens per user.
- Protect the function with infrastructure rate limits/monitoring before release, especially new-token verification. Do not log purchase tokens, JWTs or service credentials.
- With license testers on an internal Play track, verify actual purchase, pending approval, cancellation, renewal, restore after restart/reinstall, wrong app account, acknowledgement/refund behavior, existing Stripe access and expired-account access to billing/settings/deletion. No live purchases were performed by this change.

## 3. Privacy, deletion and content operations

- Current public privacy/deletion contact is `songlist112@gmail.com`; app default and configuration example match it. Confirm it is monitored. `PRIVACY_CONTACT_EMAIL` can change in-app contact; update `public/policies/index.html` to match if changed.
- Host `public/policies/index.html` on a public HTTPS URL without login or payment links. Use its URL for Privacy policy and its `#delete-account` section for the Console deletion resource. Verify anonymous mobile access and email request delivery. Files in this repo are not automatically published.
- Read and approve the factual disclosures against actual business practices, Supabase hosting/backup retention and payment records. The published target is fulfillment within 30 days. Assign an operator who can honor it. Record exact mandatory retention periods where applicable; do not use vague retention as an excuse to keep all data.
- In-app deletion requests are durable requests, not instant deletion. Monitor `account_deletion_requests` at least daily using a secure server/admin workflow. Email requests must enter the same process. Requests need no subscription; email needs no app or login.
- Fulfill a verified request: identify the authenticated UUID; verify ownership for email requests without collecting passwords; arrange subscription cancellation with the original provider; revoke access/sessions and prevent new writes; list owned storage objects **before** removing rows; remove attachment files using the Storage API; transactionally remove owned content and support history while preserving other users' and shared catalog content; delete the Auth user using the Admin API; verify remaining references and files. Handle non-cascading ownership FKs explicitly. Never delete storage metadata directly instead of using Storage API. A failed cleanup remains open and retryable; do not report success until verified.
- Revoke and verify any still-valid access tokens cannot restore deleted content. Verify cached local data is removed or instruct the user to clear app data on each device after fulfillment. A deletion request itself does not cancel recurring billing or erase data. Do not silently auto-delete real accounts during testing.
- Complete Data safety using actual flows: Google profile/account data, app content/preferences, support data/images, selected files and purchase identifiers/state. Confirm SDK/provider collection and sharing definitions using Console guidance. An app policy page is not evidence that the deployed DB/RLS or service providers comply.
- Confirm rights for distributed lyrics, recordings, sheet music, artwork and the master library. Private personal uploads and support messages are not evidence of public social features; re-evaluate UGC moderation requirements if public posting/sharing is introduced.
- Provide working reviewer access; test Google sign-in with the **Play App Signing** certificate, not only the local upload certificate. Review target audience, content rating, ads, permissions and app access declarations honestly.

## 4. Build and submit

- Android CI expects secret `SONG_LIST_DART_DEFINES_JSON` containing only the public fields in `dart_defines.example.json`; required fields include Play product IDs. Other keys are rejected to reduce accidental secret bundling. Local builds use `dart_defines.local.json`. Existing local config has not been silently rewritten.
- Use a fresh version code higher than all uploaded releases. This change does not assume which code Play last accepted.
- Run format, `flutter analyze`, `flutter test`, `dart tool/check_workflows.dart`, and `node --experimental-strip-types --test supabase/functions/play-billing/verification_test.ts supabase/functions/play-billing/handler_test.ts`. Complete tests before the release build; concurrent Flutter test/build processes share generated plugin registration. Use Deno to check/deploy Edge Functions in your deployment environment.
- Build signed AAB with public configuration. Decode final AAB manifest and verify package, version, target SDK, billing permission and no broad photo/video/audio/storage permissions. Keep application ID and original upload key.
- Check Play pre-launch report, actual device flows, published URLs and all release gates before resubmitting. Never claim Google approval from local tests or a successful build.

## Policy references

- https://support.google.com/googleplay/android-developer/answer/9858738
- https://support.google.com/googleplay/android-developer/answer/10788890
- https://support.google.com/googleplay/android-developer/answer/10144311
- https://support.google.com/googleplay/android-developer/answer/13327111
- https://developer.android.com/google/play/billing/security
