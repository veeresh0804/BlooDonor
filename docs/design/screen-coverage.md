# Screen inventory and coverage
23 existing presentation entry files audited. RegisterOtpScreen is an additional route inside register_screen.dart; donor overview/history/profile tabs and hospital overview/requests/insights are included under their homes. No existing presentation entry file is intentionally excluded.

| Area | File(s) | Applied redesign / boundary |
|---|---|---|
| Startup | auth_gate.dart | branded explicit demo fallback; session reset logic preserved |
| Role/loading | role_router.dart | skeleton/error/retry/completion routing |
| Login | login_screen.dart | responsive AuthSurface, clear phone action |
| OTP | otp_screen.dart | numeric validation, autofill, errors/resend feedback |
| Register | register_screen.dart | role selection, details, registration OTP |
| Profile completion | complete_profile_screen.dart | consistent account form |
| Donor overview/history/profile | donor_home.dart | blood group hero, actual matching/points/cooldown, responsive navigation, honest history errors |
| Donor onboarding | donor_profile_setup.dart | shared header/form width and clinical boundary |
| Emergency | emergency_card_screen.dart | readable requirement/action hierarchy; unknown distance; consent referral route |
| Health check | health_check_screen.dart | preflight sections, attestation not clinical clearance |
| Journey | journey_screen.dart | actual-state animated tracker and bounded layout |
| Cooldown | cooldown_override_screen.dart | clear recovery warning, no invented remaining days |
| Certificate | certificate_screen.dart | owner-authorized private PDF preparation and web print view; direct PDF uses a Latin font |
| Hospital overview/requests | hospital_home.dart | operational metrics, verification, create/request actions, rail/bottom nav |
| Hospital onboarding | hospital_profile_setup.dart | bounded profile form with editable city and verified map location |
| Request creation | create_request_screen.dart | shared hierarchy/validation and loading |
| Request detail | request_detail_screen.dart | shared blood-group Hero, requirements, outcomes |
| Live tracker | request_live_tracker.dart | narrow RPC data, shared Hero, live state, confirmations |
| Leads | leads_screen.dart | consent/privacy framing, loading/empty/error/retry |
| Confirm donation | confirm_donation_screen.dart | explicit clinical/recording step, same server RPC |
| Ratings | rate_donor_screen.dart | accessible selected stars and form hierarchy |
| Analytics | hospital_analytics.dart | loaded-record counts/real demand, no fabricated graphs |
| Community | community_sos_screen.dart | requirement card, consent form, persisted-only success |

Rendering: donor/hospital/login/SOS actually rendered at390px and1440px with Inter+MaterialIcons, eight PNGs in previews/. Synthetic fixtures are clearly marked. Responsive widget tests also cover auth light/dark360/1440, donor health/emergency/certificate, hospital forms/leads/detail/analytics and narrow large-text shared cards. This does not mean every page was captured or tested on physical devices.
