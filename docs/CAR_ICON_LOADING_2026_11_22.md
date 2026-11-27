# Faster car icon loading

**CI01** restores saved profile, dropdown and Garage car pictures in one background PNG read batch. It reads the selected car first and uploads up to two textures per frame. The selected picture can still restore immediately before the header is shown or on resume. A fully prepared, inactive Garage no longer blocks rendering a missing picture.

**CI02** shows the warm dropdown at full opacity on its first draw and keeps a short opening movement. Reopening it with resident textures skips cache requests and refresh notifications.

**CI03** gives saved pictures a dedicated build fingerprint. Editor, race, audio and cache scheduling edits can retain the PNGs across builds. Changes to rendering inputs, car models, equipped paint or parts still refresh the relevant appearance. The first generated build with this fingerprint can regenerate pictures saved under older build keys.

## Desktop verification

On the RTX 3090, the median time to observe all six cached textures at 60 FPS fell from 124 to 71 ms on Compatibility. At 30 FPS it fell from 223 to 131 ms. Desktop Vulkan measured 80 ms at 60 FPS and 134 ms at 30 FPS after the change. The measured warm dropdown was fully opaque 3–12 ms after opening across the two renderers. The settled Compatibility opening previously reached full opacity at 218 ms. The timing fixtures use already cached local PNGs.

Both renderers passed 266 timing and cache checks each and 23 actual dropdown checks each. Compatibility passed 35 capture policy checks and 45 equipped picture checks. A separate Compatibility process restored two pixel-matched paint and kit icons from disk with zero captures. Headless passed 36 startup, resume and mixed-cache checks, 18 key checks and parsing of 625 production scripts. The build identity fixture passed 39 checks and the full identity generator succeeded in a private output directory. Physical Android testing was not performed.

[Compatibility first dropdown draw](../build/car-icons-2026-11-22/compat-dropdown-offline/warm-dropdown.png) · [Desktop Vulkan first dropdown draw](../build/car-icons-2026-11-22/mobile-dropdown-offline/warm-dropdown.png) · [Compatibility before](../build/car-icons-2026-11-22/before-compatibility/report.json) · [Compatibility after](../build/car-icons-2026-11-22/after-compatibility/report.json) · [Desktop Vulkan after](../build/car-icons-2026-11-22/after-mobile/report.json)

The first baseline audit restored only one PNG by its actual-App deadline. After the change, the actual-App audits found all six ready while the restoring screen was still up, with zero captures. The audit deadline was extended for the current startup sequence. The standalone six-picture measurements use the same timing interval before and after. Initial isolated native runs used the debug loopback default and failed their offline assertions. Both dropdown tests and the capture policy test passed on repeat with the backend disabled.

## Source scope and commands

- `game/core/app.gd` and `game/ui/header_car_{appearance_cache,icons,motion,picker}.gd` implement the runtime changes.
- `scripts/build_identity.ps1` generates the appearance fingerprint. The test scripts cover the fingerprint, batched and immediate reads, actual dropdown frames and the prepared-workshop policy.
- Used pinned Godot 4.7.2 with `--path game --audio-driver Dummy --script res://tests/<script> -- --evidence-root=<isolated output>`. Used `--rendering-method gl_compatibility` or `mobile` at 1280 × 720 for `audit_car_picture_loading.gd`, `test_header_dropdown_delivery.gd`, `test_header_capture_fences.gd`, `test_header_equipped_cache.gd` and `test_car_picture_restart_cache.gd`. The restart test shared only its private `--records-root` between separate `--phase=seed` and `--phase=restore` processes. Used `--headless` for `test_profile_picture_background.gd`, `test_header_revision_key.gd` and `test_editor_shipping_parse.gd`.
- Ran `powershell -NoProfile -ExecutionPolicy Bypass -File scripts/test_build_identity.ps1` and `Write-ClientBuildIdentity` with a private destination root. The generated identity in the live project was left to the normal build.
- [Reviewable task patch](../build/car-icons-2026-11-22/source.patch)
