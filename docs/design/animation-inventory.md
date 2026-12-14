# Motion inventory
| Surface | Implementation | Purpose / reduced motion |
|---|---|---|
| Page navigation | LifePulsePageTransitionsBuilder, short fade/2.5% slide | continuity; returns child immediately when disableAnimations |
| Dashboard entry | LpEntrance AnimatedSlide220–360ms by order | once per mounted card, no content interaction delay; zero offset/duration for reduced motion |
| Status badge | LpStatus AnimatedContainer220ms | makes legitimate status changes legible; zero duration when reduced |
| Recorded metrics | LpAnimatedCounter TweenAnimationBuilder240ms | only actual numeric value updates, no initial fabricated growth; final-value semantics, zero duration when reduced |
| Journey | LpJourney AnimatedContainer connectors350ms/steps240ms | actual model states only; zero duration for reduced motion |
| Request blood group | Hero matching request-blood-ID on card/detail/tracker | shared context; source disabled under reduced motion |
| Button press | Material feedback and LpButton selection haptic | tactile acknowledgment where supported; action is immediate |
| Availability/selection | Material Switch/Radio/IconButton states | native focus, selection and state feedback |

No decorative looping emergency pulse remains. Skeletons are static, content-shaped placeholders; not flashing/shimmer loops. No animation package dependency was added.
[Flutter Hero documentation](https://docs.flutter.dev/ui/animations/hero-animations) was consulted. Controller/disposal checks remain in tests and source review; physical-device performance/haptic behavior has not been measured.
