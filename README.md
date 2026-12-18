# BlooDonor

A Flutter app for coordinating blood requests between hospitals and donors. Supabase provides authentication, PostgreSQL with row-level security, Realtime and Edge Functions. Firebase Cloud Messaging is used for push transport. The UI uses the LifePulse Crimson & Ivory design system.

## Features

- Donor profiles, availability, eligibility, matching and donation journeys
- Hospital requests, donor responses, cancellation, confirmation and insights
- Community SOS, referrals and organization review workflows
- Donation records, certificates, emergency contacts and optional family SMS
- Notification preferences and browser/mobile push integrations

Some features require the staged database changes and provider configuration described below. The repository does not establish that a hosted environment is ready for use.

## Run locally

Install Flutter and the Dart SDK bundled with it. For backend tooling, install Node.js with native TypeScript support and npm.

```sh
flutter pub get
flutter run
```

Without Supabase configuration, the app opens a local demo. Demo data and edits are in memory and do not create accounts or write to Supabase.

For a connected development build, supply your project's **public** URL and publishable key:

```sh
flutter run -d chrome --dart-define=SUPABASE_URL=https://your-project.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=your-publishable-key
```

The legacy `SUPABASE_ANON_KEY` is also supported. The app does not read `.env` automatically. Never pass service-role keys, provider secrets or signing credentials to Flutter.

### Optional local phone preview

For a debug-only UI preview, run:

```sh
flutter run -d chrome --dart-define=TEMPORARY_PHONE_LOGIN=true
```

Enter a 10-digit number and its first six national digits as the preview code. No SMS is sent and no Supabase session is created. This flag is disabled in profile and release builds. Omit it to use the normal login flow.

## Backend and rollout

The reference SQL chain lives in `supabase/migrations/`. Additional feature SQL is staged separately in `supabase/feature-migrations/`; it is not automatically applied by running the app. Review the [feature migration inventory and prerequisites](supabase/feature-migrations/README.md) before any rollout. Validate the baseline, migration order and data constraints in a disposable Supabase environment first. Hosted changes require separate review and authorization.

Edge Functions and database jobs require server-side configuration. Push delivery defaults off; enabling it requires the worker, scheduling and provider credentials. Organization reviewers must be provisioned by a trusted operator. Family SMS requires consent and separate provider configuration. See the inventory for details and limitations.

### Push and platform setup

- Android and iOS push require Firebase configuration; iOS also requires APNs and signing.
- Browser push requires a secure context, supported browser APIs and user opt-in. Supply the public `FIREBASE_WEB_API_KEY`, `FIREBASE_WEB_PROJECT_ID`, `FIREBASE_WEB_MESSAGING_SENDER_ID`, `FIREBASE_WEB_APP_ID` and `FIREBASE_WEB_VAPID_PUBLIC_KEY` as Dart defines.
- Windows supports the desktop portal; use a supported browser for push.
- Keep release signing material outside Git. Android reads `BLOODONOR_ANDROID_KEYSTORE`, `BLOODONOR_ANDROID_KEYSTORE_PASSWORD`, `BLOODONOR_ANDROID_KEY_ALIAS` and `BLOODONOR_ANDROID_KEY_PASSWORD` from the build environment. Configure the iOS signing team and provisioning profile in Xcode.

## Checks

```sh
flutter analyze
flutter test
npm ci --ignore-scripts
npm run backend:typecheck
npm run backend:test
```

`npm run backend:dbtest` runs local PGlite SQL checks with substitutes for some Supabase services and extensions. It does not certify PostgreSQL 17 or hosted behavior. `npm run backend:baseline` generates modeled local schema metadata; it does not connect to or repair a hosted database. Keep any hosted exports and comparisons outside Git.

## Design

[LifePulse design system](docs/design/design-system.md) · [Screen coverage](docs/design/screen-coverage.md) · [UI report](docs/design/ui-redesign-report.md) · [Preview images](docs/design/previews/)

## Repository layout

- `lib/` — Flutter app, feature screens and data services
- `supabase/migrations/` — reference database migrations
- `supabase/feature-migrations/` — staged feature SQL and rollout notes
- `supabase/functions/` — Edge Function source
- `test/` and `supabase/tests/` — local regression checks
