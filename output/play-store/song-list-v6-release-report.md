# Song List Android release verification — 2026-11-14

## 1. Completion Status

Release artifact and automated verification complete. Physical-device installation, launch and installed-permission checks passed. Signed-in picker/upload testing blocked by observed Google login failure. Google Play upload/review pending. No Play approval claimed.

## 2. Summary

Release version **1.0.0**, version code **6**, application ID **com.takas.songlistapp**.
User confirmed highest uploaded Play version code is 4. Code 6 also avoids reusing the existing local code-5 artifact.

Generated AAB:
`C:\Users\takas\Desktop\DevFiles\Freelance Project\song-list\mibile-client\my_app\build\app\outputs\bundle\release\app-release.aab`

Identical delivery copy:
`C:\Users\takas\Desktop\DevFiles\Freelance Project\song-list\mibile-client\output\play-store\song-list-v6-no-media-permissions.aab`

AAB SHA-256: `EF78A7119BCDC892C9AF8CD50B721935FE55FEF65CBB0511A9F3D0E3A88FAF82`

## 3. Files Modified

- `my_app/pubspec.yaml`: increased existing local version 1.0.0+4 to 1.0.0+6.
- `my_app/android/app/src/main/AndroidManifest.xml`: clarified permission-removal comment to identify open_filex. Existing four removal directives retained.
- New release evidence and delivery files under `output/play-store/song-list-v6-*`.

Existing changes to `.gitignore`, release signing configuration, app label, and permission-removal directives predated this task and were preserved. No application code, dependency version, application ID, keystore, or signing configuration changed by this task.

## 4. Changes Made

Root cause: **open_filex 4.7.0**, used to open attachments, declares broad permissions in its Android library manifest. **file_picker 10.3.10 does not declare these permissions.** The release manifest merger report attributes all four rejected permission declarations to `[:open_filex]`.

App-level `tools:node="remove"` directives exclude:

- `android.permission.READ_MEDIA_IMAGES`
- `android.permission.READ_MEDIA_VIDEO`
- `android.permission.READ_MEDIA_AUDIO`
- `android.permission.READ_EXTERNAL_STORAGE`

All 87 manifest inputs referenced by the fresh release merger report were inspected. No other input introduced broad media/storage permissions. Registered Android plugin source manifests were also inspected. These overrides remain in project source for future merges; do not remove them during dependency updates.

Both picker callers remain unchanged. Song attachments support PDF, DOC, DOCX, TXT, JPG, JPEG and PNG. Support attachments support JPG, JPEG, PNG and WebP. file_picker uses Android `ACTION_OPEN_DOCUMENT` for these custom file selections and copies selected content into app-private cache. Downloaded attachments use private temporary/documents directories. open_filex skips broad storage permission requests for app-private paths and uses FileProvider URI grants. Existing upload code reads local files; no gallery scan is required.

## 5. Validation Checklist

- PASS: `flutter build appbundle --release --dart-define-from-file=dart_defines.local.json`.
- PASS: `flutter build apk --release --dart-define-from-file=dart_defines.local.json` for device testing.
- PASS: `flutter analyze` — no issues.
- PASS: `flutter test` — 160 tests, including authentication, attachment display/open callbacks, durable image storage, validation and synchronization.
- PASS: `git diff --check`.
- PASS: bundletool 1.18.3 `validate` on final AAB.
- PASS: bundletool decoded every module manifest in final AAB (one module: base).
- PASS: fresh merged release manifest and decoded AAB manifest contain none of the four removed permissions, `WRITE_EXTERNAL_STORAGE`, `MANAGE_EXTERNAL_STORAGE`, or `READ_MEDIA_VISUAL_USER_SELECTED`.
- PASS: package, version name and version code verified from decoded AAB manifest.
- PASS: `jarsigner -verify` — jar verified. Java JarFile verification additionally read and validated all 373 signed non-META-INF entries against the existing upload certificate.
- PASS: signed release APK installed with `adb install -r` and launched on physical Android 16 / API 36 device. Installed package reports 1.0.0+6, minSdk 24, targetSdk 36; no broad media/storage permissions in installed package. App process and login UI present.
- FAILED: live Google sign-in. User attempted account selection and reported error/return to login; device UI independently showed `Google sign in failed. Please try again.` App process remains running. Root cause of this separate failure is unconfirmed; no authentication code changed and pre-change device login was not tested.
- BLOCKED: physical-device picker launch, image selection, document selection and upload/download/open round trip require sign-in. Automated tests and source inspection do not establish these runtime results. No broad permission was granted to bypass the login or picker restrictions. Screenshot protection remained enabled.

Build tools: Flutter 3.44.9, Dart 3.12.2, Java 17. Existing local public environment configuration supplied; configured fields populated. Values and signing passwords excluded from this report.

## 6. Quality Review

Minimal configuration change; existing file picker, upload, storage, authentication and UI code preserved. No dependencies added or updated. No new runtime logic requiring new unit tests. Fresh artifact inspection verifies actual merged result rather than merely matching source directives.

Evidence beside this report: `song-list-v6-base-manifest.xml`, `song-list-v6-manifest-merger-report.txt`, `song-list-v6-manifest-audit.json`.

## 7. Security Review

Application ID and existing release signing configuration preserved. Upload keystore not regenerated or overwritten; its SHA-256 was unchanged before and after build.

Upload certificate SHA-256: `56B79D166D884926CB107C00BCB9933F5A53FABAB8FC1758A91D2281A60734CF`.

Signing certificate matches the local existing upload keystore. Comparison against Play Console's registered upload certificate remains a Console-side check.

Required remaining permissions preserved: ACCESS_NETWORK_STATE, INTERNET, POST_NOTIFICATIONS, WAKE_LOCK, RECEIVE_BOOT_COMPLETED, FOREGROUND_SERVICE and the package-specific signature permission DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION.

jarsigner reported the self-signed certificate/untrusted chain, absent timestamp, ignored ZIP POSIX metadata and JarInputStream manifest-order warnings. Verification succeeded; the independent JarFile check validated every payload entry. Play acceptance remains unverified.

## 8. Performance Review

No runtime algorithm or network/storage behavior changed. No performance benchmark needed for permission declarations and version metadata.

## 9. Remaining Work

Device is connected and release APK installed without clearing data. Diagnose Google login failure, then test picker cancellation, JPG/PNG selection, PDF/TXT selection, attachment save/upload and reopening/downloading attachments. No successful live authentication or upload is claimed. Existing app-private attachments should remain accessible by source inspection; arbitrary shared-storage paths are intentionally unsupported without grants.

Build emitted an existing Kotlin Gradle Plugin migration warning for file_picker, screen_protector and workmanager_android. Current build succeeds; future Flutter upgrades need compatibility review. No unrelated plugin/Gradle migration performed.

## 10. Next Recommended Task

Resolve live Google login and complete device smoke test before rollout. Then upload the verified code-6 AAB to Closed Testing. Review the processed bundle's permission list in App bundle explorer. Remove or replace permission-bearing bundles retained in affected drafts/releases across tracks as Console requires. Review App content's photo/video permission status and Policy status, then submit the compliant release for review. Do not claim broad gallery access that the app does not use. Google documents that apps without a qualifying broad-access use case must remove these permissions and may use system pickers: https://support.google.com/googleplay/android-developer/answer/16935362?hl=en

Google Play upload, registered-certificate comparison, policy review and approval were not performed.
