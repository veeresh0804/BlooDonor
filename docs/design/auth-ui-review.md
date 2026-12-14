# LifePulse authentication UI review

15 November 2026. Supabase is the only active backend. No Convex files were recreated.

Implemented a responsive authentication shell in lib/features/auth/presentation/auth_surface.dart: bounded reading width, two-column introduction/form at desktop sizes, stacked scrollable mobile layout, themed cards, crimson icon treatment, phone-verification context and accessible selected-role cards. Uses the shared LifePulse components and color scheme for light/dark contrast; no fixed white role cards remain.

Redesigned login_screen.dart, otp_screen.dart, register_screen.dart (including RegisterOtpScreen), complete_profile_screen.dart, role_router.dart loading/error states and auth_gate.dart demo startup presentation. Phone login, role selection, registration details, verification callbacks, profile completion, sign-out and navigation still call their existing AuthProvider contracts. All controllers remain disposed. AuthGate's session subscription/account-provider reset/popUntil behavior was preserved; changes there are limited to presentation/imports and formatting.

OTP entry now rejects six nonnumeric characters before calling the provider, supports one-time-code autofill, and retains six-digit numeric input. Send/resend/verify actions preserve loading disablement and server errors. Successful resend acknowledgment appears only after sendOtp returns true. Error banners use live-region semantics. Demo startup explicitly labels sample data and does not imply a configured live backend. No operational/clinical guarantees or invented activity metrics were added.

Verification: flutter analyze --no-pub lib/features/auth/presentation test/auth_design_test.dart passed with no issues. flutter test --no-pub test/auth_design_test.dart passed eight widget tests: all five auth form screens at 360/1440 pixels in both light and dark themes; invalid phone blocked before provider invocation; six-letter OTP blocked before verification; provider error visible/loading submit disabled; unconfigured small-screen startup labeled demo without layout exceptions. Tests inject a fake AuthProvider and do not send SMS or access hosted data. Parent independently rendered login previews at 390/1440 with bundled Inter; see docs/design/previews.

Boundaries: widget tests do not establish actual +91 SMS delivery, OTP expiry, session/JWT correctness, platform accessibility screen-reader behavior or full hospital verification. Real Supabase provider configuration and device/browser end-to-end flows remain necessary.

Product naming correction: visible brand remains BlooDonor; LifePulse names the design system only. The secondary editorial tagline is omitted below 868px to bring mobile forms closer to the top. Analyzer passed again with no issues and all eight widget checks passed after this correction.
