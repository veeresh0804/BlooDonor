# LifePulse — Crimson & Ivory
BlooDonor is the product. LifePulse names its healthcare UI system. The design emphasizes readable requirements, explicit status, consent and fast actions rather than decoration.

| Token | Value | Use |
|---|---|---|
| Primary / dark crimson | #B91C32 / #881527 | primary actions / brand feature card |
| Ivory / white | #FFF9F6 / #FFFFFF | page and card surfaces |
| Ink / secondary | #17212D / #667085 | text hierarchy |
| Rose / mint | #FCE8EC / #E9F7F0 | quiet state surfaces |
| Success | #16845E | positive status, never clinical clearance |
| Warning | #F59E0B | accent; darker #9A5800 used for readable amber text |
| Border | #E9E6E4 | low-elevation separation |

app_theme.dart defines light/dark ColorSchemes and Material3 component themes. Inter is bundled in assets/fonts with SIL OFL license; no runtime font fetch. Display30–36, page26, section21, body14–16 and metadata12–13 have consistent weight/line-height. Spacing scale4/8/12/16/20/24/32/40/48 is available in AppSpacing; common reading surfaces/panels centralize spacing. Some legacy local form spacing remains explicit.
Cards use20px radii, feature surfaces24, input14, buttons16, sheets24. Controls target at least48px. No fake charts/activity feeds were introduced.
Shared widgets: LifePulsePage, LpHeader, LpCard, LpSection, LpStatus, LpEmptyState, LpSkeleton, LpEntrance, LpMetric, LpAnimatedCounter, LpButton, LpJourney; plus RequestCard, BloodGroupBadge, UrgencyBadge and LoadingOverlay. AuthSurface composes these for responsive onboarding.

The official [Cupertino icon asset package](https://pub.dev/packages/cupertino_icons), published by flutter.dev, was added and locked after the web compiler identified a missing framework icon font. It supplies assets, not an animation framework. Final web build includes both Material and Cupertino fonts without the warning.
Core text/primary foreground pairs meet4.5:1 in both theme configurations by automated luminance tests. Dark scheme availability is not a complete all-screen dark accessibility certification; default remains light.

Research: [Material color roles](https://m3.material.io/styles/color/roles) informed semantic roles; [Flutter accessibility guidance](https://docs.flutter.dev/ui/accessibility) informed48px targets, text scaling and contrast checks. Exact native APIs were verified against the installed Flutter SDK.
