# Garage cleanliness uses the reduced model

**GRW01** The cleanliness inspector samples the model already in the Garage. It uses the existing wash-picking meshes and prepares them on demand when a dirty car opens Appearance or Parts before the player washes it. Shadow-only proxy meshes are excluded from the exterior survey. The previous reference-car construction has been removed from this path. [Inspector](../game/ui/garage_cleanliness.gd)

**GRW02** The ray grid uses 18 stations per axis independently of the existing 16-cell wash-mask grid. The original 16-station pattern on the reduced Volt underestimated a heavy film near the cleanliness cutoff. The 18-station survey agrees with the higher-resolution checks and keeps existing residue thresholds. The extra rays run when the exterior sample cache is rebuilt. [Survey and commands](evidence/garage-reduced-wash-2026-11-18/verification.json)

**GRW03** The Garage regression opens a dirty car before any wash input and checks that the eligibility samples equal the reduced model's actual exterior samples. [Integration test](../game/tests/test_garage_clean_customisation.gd)

## Verification

- Exterior sampling passed 54 checks per model tier, including hidden underbody, faint residue, missed doors and completed washing. Super Wash passed 299 checks and production parsing passed 599.
- The Garage customisation suite passed 393 of 394 headless checks and 418 of 419 checks on each desktop renderer. The Forklift heavy-film assertion also failed on the preceding full-detail sampling path. The separate light-film suite passed 47 of 48 checks with the same Kart grading failure in both versions.
- The first 16-station candidate admitted the Volt with heavy film. A per-region threshold experiment rejected previously accepted light film and was discarded. The final 18-station candidate passes the original Volt and light-film checks, apart from the preceding Kart result.
- Compatibility and desktop Mobile captures show the dirty and washed Garage states. Physical Android testing was not performed. [Dirty Garage](evidence/garage-reduced-wash-2026-11-18/compatibility-dirty.png) · [Washed Garage](evidence/garage-reduced-wash-2026-11-18/compatibility-clean.png) · [Desktop Mobile washed Garage](evidence/garage-reduced-wash-2026-11-18/mobile-clean.png)
