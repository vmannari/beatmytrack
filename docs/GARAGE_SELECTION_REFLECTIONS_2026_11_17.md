# Garage reflection alignment (2026-11-17)

The car-selection camera uses `h_offset` to place the car beside its statistics. The two planar reflection cameras copied its transform, FOV and aspect mode, but omitted its optical offsets. This displaced the reflection while browsing. The selected-car view clears the offset, explaining why that view already looked correct.

- **GRA01:** Retain reflections and mirror the camera's horizontal offset with the correct sign for its reversed X basis; retain the vertical offset. Include both offsets in the reflection synchronization key.
- **GRA02:** Remove the preceding attempt to hide reflections during car replacement. Both the selection view and the transition retain their reflections.
- **GRA03:** Verify physical mirror projection and capture the actual Garage page, all six cars, two window sizes, zoom/rotation, offset-only changes, selected-car view, return to selection and hide/show.

Production changes: `game/ui/garage_reflections.gd`; `game/ui/car_showroom.gd` returns exactly to its Git HEAD content by removing this conversation's temporary hiding behavior. Regression fixture: `game/tests/test_garage_reflection_alignment.gd`.

## Results

| Check | Actual result |
| --- | --- |
| Task-start Compatibility control | 50 checks, 29 failures: 18 displaced projections and 11 transition-hiding failures |
| Corrected Compatibility | 50 checks, 0 failures |
| Corrected desktop Mobile/Vulkan | 50 checks, 0 failures |
| Existing selection feedback, Compatibility | 53 checks, 0 failures |
| Existing opening reflections, Compatibility | 18 checks, 0 failures; deck 46,469 / floor 22,891 affected pixels |
| Existing opening reflections, desktop Mobile | 18 checks, 0 failures; deck 45,829 / floor 22,891 affected pixels |
| Existing selected-car image, before/after Compatibility | PNG bytes identical; SHA-256 `4ef4c0218ef425f0fb67d8bbf536db252c3eca75c5e687664be269b338f1030f` |
| `git diff --check -- game/ui/garage_reflections.gd game/ui/car_showroom.gd` | Exit 0 |

The projection test compares each reflected scene point against its virtual counterpart below the physical mirror plane, in display pixels. It samples both receiving planes at 27 positions apiece. Default selection error falls from 194.53 px at 1280x720 and 166.50 px at 960x540 to at most 0.642 px and below 0.001 px respectively. Maximum corrected error including zoom is 0.739 px, within the fixed 0.8 px gate; half-resolution integer aspect rounding accounts for the subpixel remainder. No assertion was weakened after the control run.

## Views and commands

Hover browsing: [before](evidence/garage-reflection-alignment-2026-11-17/before/selection-hovercraft-960.png), [corrected Compatibility](evidence/garage-reflection-alignment-2026-11-17/compatibility/selection-hovercraft-960.png), [corrected desktop Mobile](evidence/garage-reflection-alignment-2026-11-17/mobile/selection-hovercraft-960.png). Each final renderer folder contains 15 views and its numerical `report.json`. The task-start folder retains 15 views and its rejected report. Opening-regression folders retain the existing suite's views and reports.

Engine: `C:/apps/Godot 4.7.2/Godot_v4.7.2-stable_win64_console.exe` (4.7.2, `ed1daf0bf`). Each invocation uses `--path game --audio-driver Dummy` plus:

```text
--rendering-method gl_compatibility --script res://tests/test_garage_reflection_alignment.gd -- --output=res://../docs/evidence/garage-reflection-alignment-2026-11-17/before
--rendering-method gl_compatibility --script res://tests/test_garage_reflection_alignment.gd -- --output=res://../docs/evidence/garage-reflection-alignment-2026-11-17/compatibility
--rendering-method mobile --script res://tests/test_garage_reflection_alignment.gd -- --output=res://../docs/evidence/garage-reflection-alignment-2026-11-17/mobile
--rendering-method gl_compatibility --script res://tests/test_garage_selection_feedback.gd -- --evidence-root=res://../docs/evidence/garage-reflection-alignment-2026-11-17/selection-regression
--rendering-method gl_compatibility --script res://tests/test_garage_opening_reflections.gd -- --output=res://../docs/evidence/garage-reflection-alignment-2026-11-17/opening-regression
--rendering-method mobile --script res://tests/test_garage_opening_reflections.gd -- --output=res://../docs/evidence/garage-reflection-alignment-2026-11-17/opening-mobile
```

The first invocation preceded the fix and exited 1 as intended; all five final invocations exited 0. A PNG comparison attempt using Pillow could not run because Pillow is unavailable; standard-library byte/SHA-256 comparison above succeeded without installing dependencies. Earlier 4.6.2 reflection-hiding checks are historical and do not validate this alignment repair. Their evidence remains in `build/garage-reflections-off/`.

## Scope and remaining acceptance

No physical-device test performed. Owner review after reloading the changed scripts remains. No owner process was restarted. Tests use isolated local records with the backend disabled. No car geometry, finishes, thumbnails, handling, owner saves, live services, export or deployment changes. The task-only private Git checkpoint and reversible patch preserve the shared index and concurrent work; see `evidence/garage-reflection-alignment-2026-11-17/source-checkpoint.json` and `source.patch`.
