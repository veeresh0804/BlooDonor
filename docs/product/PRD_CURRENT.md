# BlooDonor — current product requirements and delivery status

Updated 19 November 2026. No earlier PRD file was found in this checkout; this is the current local baseline, not a claim that an external document was edited.

## Product and architecture

BlooDonor coordinates blood requests between hospitals and donors. Flutter/Provider is the client; Supabase is the only backend (Auth, PostgreSQL/RLS, Realtime, Edge Functions). Firebase Cloud Messaging is push transport. Convex/Clerk setup instructions are superseded. LifePulse Crimson & Ivory is the design system; BlooDonor remains the product name.

## User flows and acceptance boundaries

| Flow | Required behavior | Current delivery |
|---|---|---|
| Authentication | Genuine verified session and account isolation for real data | Supabase flow preserved; phone provider disabled at last inspection. OTP postponed. Debug-only local phone-prefix login opens a demo, never real accounts. |
| Donor portal | Discover matched requests, manage availability, see journey/history/profile | Redesigned real screens exist; local browsable portal and feature directory are verified. Hosted integration still blocked. |
| Hospital portal | Verified hospital owns request creation, tracking, leads and confirmation | Local SQL/client checks implemented; sample portal browsable. Live end-to-end verification pending. |
| Community SOS | Minimal authorized request, consent, validated phone, persisted server-derived referral, retry without false success | Real RPC/client code and local regressions implemented; hosted APIs absent at last inspection. Demo referrals are in-memory only. |
| Matching/cooldown | Date-aware server eligibility and preference filtering; clinical screening required | New local migration corrects expired flags and future/unknown dates. Clinical policy/override review and stale UI labels remain pending. |
| Notifications | Server-authorized minimal payloads, safe token ownership and account switching | Local RPC/Edge/client protections implemented. Device registry, outbox/retries and physical-device testing pending. |
| Radius escalation | Bounded configurable elapsed-time rematching without repeated notifications or closed-request work | Not implemented; one-time 30 km cooldown fallback is not escalation. Operational and clinical rules require review. |
| Certificates/SMS | Authorized private generation/delivery with genuine provider success | Currently unavailable; no fake certificates, URLs or SMS success. |
| NGO | Defined role experience and authorized workflows | Existing NGO accounts have a read-only profile and camp workspace. Enrollment, verification, publishing and membership management remain incomplete. |

## Data and security requirements

Real account data must never be replaced by sample data on backend failure. DemoPortal is separate, clearly labeled, has no backend services and clears state on exit. Predictable phone-prefix codes are restricted to explicit debug mode; profile/release builds must use the real authentication boundary. Clinical eligibility/override cannot be granted by a client toggle or preview animation.

Protect private donor contacts/location and patient content with grants, RLS, guarded RPCs and server field ownership. Notification payloads contain identifiers and generic copy only. Use token registration/revocation RPCs, not direct writes. No privileged credentials in bundled Flutter configuration. Publishable keys are public and require correct authorization policies.

## Schema and hosted readiness

Local migrations:001–017 plus `20261119154755_cooldown_date_eligibility.sql` and `20261119154835_trigger_payload_privacy.sql` (19 files). Empty hosted migration history does not mean no schema exists; older application objects and unsafe policies were observed 16 November. Full baseline reconciliation, backup validation, isolated Supabase PostgreSQL 17 verification and explicit approval are required before hosted application. No production readiness is claimed.

## Design and quality gates

Keep responsive mobile navigation/desktop rails, directly discoverable Features tools, readable forms and error/empty/loading states, reduced motion, keyboard/touch access and text scaling. Light is the current default; all custom dark surfaces are not certified. Latest local Flutter suite:87 tests and clean analysis. Latest backend follow-up:15 mocked Edge tests, six Deno checks,41 SQL assertions and six catalog checks pass. Those results do not establish real OTP, delivery, concurrency or hosted extension compatibility.

The [current UI and backend parity review](../audit/feature-implementation-matrix.md#current-ui-and-backend-parity-review) tracks the saved donor journey, recorded certificates and feedback, hospital referral editing and confirmation, and notification delivery safeguards. Remaining priorities include real Auth and PostgreSQL verification, per-installation tokens and durable delivery, verified locations and clinical rules, private PDF generation and SMS, and the remaining NGO workflows. See the [hosted change gates](../audit/HOSTED_CHANGE_APPROVAL.md) for release scope.
