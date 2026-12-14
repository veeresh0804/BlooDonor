# BlooDonor
Emergency blood-donation coordination with Flutter and **Supabase only**: Auth, PostgreSQL/RLS, Realtime and Edge Functions. Firebase Cloud Messaging supplies push transport. **LifePulse — Crimson & Ivory** is the visual design system; the product remains BlooDonor.

The local Convex prototype/database cache, Clerk setup and dependencies were removed at the owner's request. No hosted database was deleted or reset. Supabase integration remains active. See [architecture](docs/audit/architecture.md) and [integration report](docs/audit/cross-agent-integration.md).

## Local setup
Tested with Flutter3.47.9, Dart3.13.7, Node26.13.0. npm development dependencies are pinned; no alternative database runtime is shipped with the app.
1. For a connected build, pass `--dart-define=SUPABASE_URL=<project-url>` and `--dart-define=SUPABASE_PUBLISHABLE_KEY=<public-key>` to `flutter run` or `flutter build`. Legacy public `anon` JWTs are supported. `.env` is no longer an application asset. Supply only public values to client builds.
2. Run flutter pub get.
3. Use an explicitly selected disposable Supabase development database to validate 001–017 and both timestamped 19 November follow-ups in order (19 files). See docs/audit/migration-reconciliation-review.md. Do not reset or apply them to a hosted project without reviewed authorization.
4. Run the app with `flutter run`. Without client configuration it opens the demo preview.
5. Android push needs Firebase configuration. iOS requires APNs and signing. Browser push uses public Firebase build settings and user opt-in. [Platform and rollout requirements](supabase/feature-migrations/README.md)

## Verification
### Temporary local phone login
For local review while SMS authentication is unavailable, run:
```sh
flutter run -d chrome --web-port 5173 --web-hostname 127.0.0.1 --dart-define=TEMPORARY_PHONE_LOGIN=true
```
Enter a 10-digit mobile number, choose Donor or Hospital, then enter its first six national digits. Example: `1234567890` uses `123456`; `+91` is excluded. No SMS is sent. The resulting session is an in-memory demo with no Supabase session, real profile access or backend writes. Returning from the demo clears its session and code. The switch requires debug mode, is off by default and is ignored in profile/release builds. Remove the flag to restore the preserved real Supabase login and registration screens.
After login, use Overview, Requests, Journey/Insights, Features and Profile. The Features tab opens all role-specific preview tools. Sample requests/referrals and profile/preferences edits stay local and reset on exit. Certificate export, real donation confirmation and provider delivery remain unavailable. See [portal visibility fix](docs/design/portal-visibility-fix.md).

```sh
flutter pub get
dart format .
flutter analyze
flutter test
npm ci --ignore-scripts
npm run backend:typecheck
npm run backend:test
npm run backend:dbtest
npm run backend:baseline
```
Deno checks the Edge entrypoints, including the outbox worker. Node tests mock delivery. The `backend:dbtest` command uses disposable in-memory PGlite PostgreSQL for core SQL/RLS assertions, with stubs for unavailable Auth, Vault, HTTP, and extension behavior. [Verification boundaries](docs/audit/database-verification.md)
backend:baseline generates modeled schema metadata and a migration hash manifest. It does not connect to Supabase or repair migration history; a separately captured read-only hosted export is needed for comparison. [Baseline workflow and limitations](docs/audit/schema-baseline-workflow.md).
For real hosted comparisons, keep both the export and `--out` comparison directory private/outside Git: defaults/policy metadata can contain sensitive literals. Repo baseline outputs are local modeled data only.

## Integrated security contracts
The staged Flutter client uses the per-installation notification RPCs in the feature migrations. Community referrals use `get_community_sos` and `submit_community_lead` with minimal projections, consent, and server-derived ownership. The hospital tracker reads `get_hospital_donor_summaries`. [Feature migration order and rollout requirements](supabase/feature-migrations/README.md)

Database triggers require pg_net and Vault secrets SUPABASE_URL/SUPABASE_SERVICE_ROLE_KEY. Notification Edge functions require the matching server credential and FCM_SERVICE_ACCOUNT_JSON. Keep gateway JWT settings consistent and server keys outside Flutter. These settings were not remotely changed.
The outbox worker defaults to delivery off. Only the exact server setting `NOTIFICATIONS_ENABLED=true` permits delivery after service authentication. Deploying source and enabling real delivery are separate authorized actions.
This is not an instant global kill switch: secret/redeployment propagation can lag for existing isolates, and in-flight sends cannot be cancelled.

Family SMS requires a consented emergency contact and configured provider. Certificate export requires the staged private Storage bucket and the matching Edge handler.

## Design and readiness
[LifePulse system](docs/design/design-system.md), [screen coverage](docs/design/screen-coverage.md), [actual fixture previews](docs/design/previews), [test results](docs/audit/test-results.md), [production readiness](docs/audit/production-readiness.md).

The Appearance menu offers Light, Dark, and Use device setting. Light is the initial default, and the selected appearance is stored on the device. Live donor and hospital workspaces show connection status and refresh server reads on recovery. [Remaining release work](docs/audit/remaining-work.md)

## Native release configuration

- **Android.** Release builds read `BLOODONOR_ANDROID_KEYSTORE`, `BLOODONOR_ANDROID_KEYSTORE_PASSWORD`, `BLOODONOR_ANDROID_KEY_ALIAS`, and `BLOODONOR_ANDROID_KEY_PASSWORD` from the build environment. Keep the keystore and passwords outside the repository. [Android signing documentation](https://developer.android.com/studio/publish/app-signing)
- **iOS.** On a Mac, configure the signing team, provisioning profile, Firebase app, and APNs key for the Runner target. To opt in to the checked-in push entitlement, set `BLOODONOR_APNS_ENTITLEMENTS = Runner/PushNotifications.entitlements` in the ignored `ios/Flutter/BlooDonor.local.xcconfig`. Debug defaults to the development APNs environment and release defaults to production. Use `BLOODONOR_APNS_ENVIRONMENT` to match the provisioning profile if needed. [Firebase APNs setup](https://firebase.google.com/docs/cloud-messaging/flutter/get-started)
- **Windows.** The Flutter runner builds `bloodonor.exe` with the Visual Studio C++ desktop toolchain and Flutter-generated plugin files. The app supports a connected portal and manual coordinate entry. Use a supported browser for desktop push. [Flutter Windows setup](https://docs.flutter.dev/platform-integration/windows/setup)
