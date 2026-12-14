# Portal feature visibility — 19 November 2026

## Problem and correction
Temporary phone login deliberately enters DemoProvider mode. Both donor_home.dart and hospital_home.dart returned a single explanatory placeholder in that mode, hiding navigation and the redesigned feature screens. Those branches now open a shared, browsable DemoPortal. Real authenticated branches remain intact.

The portal has Overview, Requests, Journey (donor) / Insights (hospital), Features, and Profile navigation. Phones use a bottom navigation bar; widths900+ use an extended rail. A dedicated Features tab makes the tools directly discoverable without scrolling through the dashboard. Selecting a tab resets its scroll surface.

Donor tools: sample request details, acceptance/journey preview, history, community SOS referral form, emergency card, health check, achievements, certificate availability and cooldown information. Hospital tools: local request creation, request details, donor tracker, lead management, confirmation feedback, ratings, analytics and hospital profile. Both include notifications, profile editing and local preferences.

## Data and action boundaries
This is an explicitly labeled local demonstration, with small synthetic fixtures inside demo_portal.dart. It does not replace real backend data in authenticated screens. DemoPortal imports no Auth, Supabase, Firebase or backend service. Local requests/referrals/preferences/profile/journey changes live only in the portal's ChangeNotifier session and reset when it is disposed. No fake authentication tokens, real notifications, clinical approvals, certificates or server persistence are produced. Certificate export remains unavailable. Clinical screening and confirmation views explain their real prerequisites.

## Changed paths for this follow-up
- lib/features/auth/presentation/demo_portal.dart: local session, responsive navigation, feature directory and interactive preview views/forms.
- lib/features/donor/presentation/donor_home.dart and lib/features/hospital/presentation/hospital_home.dart: replace their demo-only placeholder branches.
- test/demo_portal_test.dart:11 regression tests covering navigation at390/1440, every tool opening, request validation/state, referral consent/list integration, profile/preferences/session reset,320px text scale2 layouts.
- test/lifepulse_visual_test.dart: four additional portal render scenarios.
- docs/design/previews/donor-portal-{390,1440}.png and hospital-portal-{390,1440}.png: actual rendered synthetic previews.
- README.md, docs/design/ui-redesign-report.md and this report: behavior and verification updates. Internal audit evidence is maintained separately and is not part of the public project docs.

## Verification
Flutter analysis: no issues. Complete Flutter suite:87/87 passed, including preserved auth/account/token/SOS regressions. Portal preview generation:4/4 passed with bundled fonts and icons. Mobile390 and desktop1440 donor/hospital previews were rendered and visually inspected; narrow320/text scale2 donor/hospital navigation is widget-tested. git diff --check passed. Chrome debug startup confirms temporary local login enabled and backend authentication skipped; localhost5173 responds200.

Hosted reconciliation, OTP providers, genuine persistence, notification delivery and platform release gates remain as documented in docs/audit. This change makes the local portal browsable; it does not complete those backend features.
