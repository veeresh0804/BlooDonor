# Donor UI review — LifePulse

Seven donor screens were updated locally, preserving providers/services and all server authorization. This is visual and widget-level verification, not production flow certification.

| Screen | Changed experience | Verification / limit |
|---|---|---|
| donor_home.dart | Rebuilt hierarchy: editorial introduction, crimson blood-group card, next-step recovery/availability card, actual recognition points. Removed hardcoded zero lives saved and placeholder hero prompt. Mobile navigation becomes rail at 900px. Loading skeleton, retry failure, explicit read-only demo. History failures are visible and retryable. | 390px + 1440px widget checks passed; real history still needs backend. |
| donor_profile_setup.dart | Reading-width form, clear setup introduction, three-part orientation, existing blood/preference/contact controls retained. | Static analysis passed. Fixed Hyderabad coordinates remain a backend/product limitation; no location feature invented. |
| emergency_card_screen.dart | Care-first request hierarchy, bounded reading width, entry animation replaces endless pulse, wrapping blood/urgency and distance metadata. Unknown distance text preserved. | Narrow layout/reduced-motion test passed. No synthetic distance or urgency generated. |
| health_check_screen.dart | Preflight hierarchy and explicit medical-clearance boundary, constrained question/result layout. Existing questionnaire and save flow retained. | Boundary widget check passed; clinical rules unchanged and need medical validation. |
| cooldown_override_screen.dart | Prominent recovery-first introduction, constrained warning/consent workflow. Corrected pre-existing adjacent-string/conditional syntax error. | Static analysis passed; no cooldown bypass enabled. |
| journey_screen.dart | Four-stage tracker derived from actual provider status; status and hospital actions retained; bounded layout and keyboard-focusable status controls. | Static analysis passed. Shared tracker/entry animation respects reduced motion. This represents recorded workflow state, not live GPS. |
| certificate_screen.dart | Gratitude/keepsake hierarchy with explicit export limitation; inert export controls disabled and explained; fabricated one-life claim replaced with actual date; stacked metadata prevents narrow overflow. | Honest export + narrow layout test passed. Official PDF generation remains unavailable. |

## Tests actually run

`flutter test --no-pub test/donor_design_test.dart`: **5 passed**. Initial tests exposed certificate metadata and emergency metadata/blood-group row overflows; fixed using stacked/wrapping layouts, then reran successfully. Tests use synthetic local profiles and requests. No push, SMS, or production data used.

`flutter analyze --no-pub lib/features/donor/presentation test/donor_design_test.dart`: initial finished clean after two brace lint corrections. Final post-test-addition result is recorded by parent or appended below.

Formatter limited to the seven owned donor presentation files and `test/donor_design_test.dart`.

## Boundaries

Shared typography, color tokens, common widgets and dark palette belong to parent. Task surfaces now use theme-aware background containers where safe; the application remains light pending a comprehensive dark contrast audit. Seven screens received different amounts of restructuring: overview is rebuilt, task screens preserve established controls under the new hierarchy rather than rewriting clinical/network flows. Widget checks do not replace visual review on real devices, full text-scale coverage, screen-reader review, real authentication or backend end-to-end testing. Demo preview explicitly describes unavailable real account data; it does not simulate completed donations or notifications.

## Dashboard integration completion

Added `DonorService.getMatchedRequests`: reads only requests already related to the donor's RLS-protected responses, projects request fields and hospital display name, filters active/escalating requests and current response states, orders newest-first, bounds display to 20 with explicit UI label. Overview renders real RequestCard widgets, loading/empty/error/retry and refresh; navigation preserves unknown distance. Uses optional `DonorHome.loadMatches` injection for test/preview fixtures. Query contract inspected against migration001 foreign keys and created_at. Hosted PostgREST integration remains unverified; no production data queried.

Emergency referral now routes to CommunitySosScreen's existing consent-aware authorized submission rather than retaining the duplicate weak phone-only bottom sheet. Removed that duplicate form. Certificate fixed export controls disabled; no fabricated success. Hero card radius adjusted to24.

Changed files extend original ownership with lib/features/donor/data/donor_service.dart by parent's explicit authorization. All seven presentation files, that service, donor_design_test.dart and this report contain donor-design changes. Latest targeted widget run: **5 passed** after request-list and referral integration. Final targeted analysis rerun follows lint fixes; parent records integrated outcome.
Final targeted analysis: PASS, no issues found (3.7s). Journey tracker is omitted for inactive/non-journey statuses rather than labelling them Accepted; confirmed/donated show explicit recorded-donation status.
