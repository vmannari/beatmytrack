# Garage selection reflections (2026-11-17)

GRS01: hide planar floor/platform reflections only while replacing the Garage car. Restore the preceding enabled state after completion or interruption; settled-car reflections remain enabled. Source: game/ui/car_showroom.gd. Existing independently disabled reflections stay disabled.

Validation: Godot 4.6.2 Compatibility, `--path game --rendering-method gl_compatibility --script res://../build/garage-reflections-off/check.gd`, exit 0. Actual showroom assertions passed for initial enabled state, disabled transition rig/floor/deck/both viewport updates, and restored completion state. Harness and screenshot: build/garage-reflections-off/. Initial permanently-disabled experiment was superseded after owner clarification. Initial screenshot sampled the preceding rendered frame; capture was repeated with three process frames before readback.

No physical-device test performed. Owner confirmation of the original browsing scenario and Mobile renderer acceptance remain. Historical reflection tests that require reflections throughout selection describe the superseded behavior and were not run. No owner saves, index staging, exports or deployment changed.
