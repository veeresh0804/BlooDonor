# Accessibility review
Verified locally:
- Automated core ColorScheme foreground/background contrast at least4.5:1 for light/dark surface, secondary text, primary button and primary-container pairs.
- Request card at320px with2x text scaling; an overflow in the action row was found and fixed.
- SOS at320px with2x text scaling and reduced motion; consent remains reachable by scrolling.
- Auth forms at360/1440 in both themes; hospital forms at390px with larger text; donor metadata overflows corrected.
-48px minimum standard buttons, keyboard-focusable controls, explicit loading disablement, permission/consent text, labelled logout/refresh controls and semantic loading/error feedback.
- Status uses text/icons as well as color. Blood-group badge fits its constrained emblem and retains semantic text.
- Motion responds to MediaQuery.disableAnimations. No looping emergency decoration.
- Async navigation and provider disposal guarded; protected account routes dismissed on identity changes.

Not certified: TalkBack/VoiceOver, hardware keyboard traversal through every screen, grayscale inspection, all custom dark surfaces, iOS/Android physical-device touch targets, platform haptics, offline reconnection and performance under load. Default remains light pending full dark-surface audit. No claim of WCAG conformance or legal certification.
Source guidance: [Flutter accessibility checklist](https://docs.flutter.dev/ui/accessibility).

The current source adds persisted Light, Dark, and Use device setting choices. Core forms, status labels, buttons, and tracker cards use theme-aware foregrounds and visible keyboard focus where updated. Source review and formatting were completed for this pass. Screen-reader checks, full dark-surface contrast verification, and platform testing remain pending.
