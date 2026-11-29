# Puddle and oil handling — 29 November 2026

Owner request: reduce excessive puddle slowdown and exaggerated oil handling.

LH01 removes duplicate shallow-water penalties from the surface raster and the
same placed object. Both paths now use `TrackHazards.shallow_water_factors`:
82% grip and drag of `speed * 0.12`. Previously the combined stamp/object gave
29.25% grip and `0.5 + speed * 2.15` drag. At 20 m/s this changes water resistance
from 43.5 to 2.4 m/s². This is a gameplay tune for shallow puddles, not a calibrated
water-depth or aquaplaning simulation. Deep ponds retain their existing behavior.

LH02 changes oil contact grip from 20% to 55%, full oil coating grip loss from
65% to 30%, and full water coating loss from 18% to 10%, for both lateral and
longitudinal traction. Existing distance-based pickup/recovery remains. Oil
still slides and persists longer than water. No added spin impulse or oil drag.
The accepted vector-hovercraft behavior remains independent of tire penalties.

LH03 increments physics identity from `arcade-planar-0.77` to `0.78` and rebakes
Garage performance metadata. All six clean launch signatures/times remain exact;
only the physics identity changes in that generated file. New competitive keys
therefore distinguish this handling revision. No backend deployment was done.

## Changed files

- `game/vehicle/track_hazards.gd`: shared shallow-water factors and oil contact grip.
- `game/track/native_track.gd`: stamped-water factors and duplicate application guard.
- `game/vehicle/vehicle_simulation.gd`: coating strength and physics identity.
- `game/ui/garage_performance_data.gd`: regenerated identity.
- `game/tests/test_liquid_handling.gd`: new behavioral and verifier coverage.
- `game/tests/test_hazards.gd`: revised acceptance bounds and optional physics-only run.
- `game/tests/test_volt_winter_grip.gd`: revised moderate-penalty acceptance bounds.
- This report. Existing substrate restoration and all other working changes are preserved.

## Actual verification

Pinned executable: `C:\apps\Godot 4.7.2\Godot_v4.7.2-stable_win64_console.exe`.
Commands use `--headless --path game --script res://tests/<script>.gd`.

| Script | Result |
| --- | --- |
| `test_liquid_handling` | 78 checks, 0 failures |
| `test_hazards` with `-- --physics-only` | 211 checks, 0 failures |
| `test_handling` | 88 checks, 0 failures, including complete diagnostic JSON race replays |
| `test_driving` | 72 checks, 0 failures |
| `test_kart_winter_grip` | 55 checks, 0 failures |
| `test_volt_winter_grip` | 65 checks, 0 failures |
| `bake_garage_performance` | Six cars regenerated; exit 0, with six ObjectDB/three resource shutdown warnings |

Total final passing checks: 569. Liquid checks include each vehicle, raster-only
and object-only equivalence, overlapping puddles, bridge isolation, moderate
speed loss, bounded oil carryover sliding, recovery, and exact per-tick gameplay
versus frozen verification-track state through pickup and dry recovery.

In 0.25-second half-throttle comparisons, wheeled vehicles entering at 12 m/s
lose an additional 0.361–0.382 m/s versus dry ground. At 24 m/s the road cars and
Kart lose 0.719–0.725 m/s; the Forklift loses 0.195 m/s due to its lower speed cap.
Hovercraft trajectories remain identical to dry-ground controls.

The unrestricted `test_hazards` run passes its physics section but stops at
`deleted tree document saves: This file contains unsupported track data.` in
the editor workflow. That wider suite is **not passed**. The liquid changes
do not modify document validation or saving. Its failure is retained in the logs.

Initial new-test runs caught an incorrect assumption that Hovercraft uses tire
drag and an exact float comparison against 0.55; tests now assert the existing
air-cushion isolation and use approximate float equality. Initial Volt assertions
required the superseded >50% grip loss and were updated to bounded, moderate loss.
An attempted standalone `test_lightweight_verifier` invocation lacked its required
fixture/proof arguments, produced a script error and was stopped; no pass claimed.
The dedicated liquid test exercises the real frozen verification track instead.

Raw final logs and the broader hazard failure are in
`docs/evidence/liquid-handling-2026-11-29/`. A task-only review patch is in
`build/liquid-handling-20261129.patch`; it excludes earlier substrate changes.
`git diff --check` passes for the task files.

Physical Android testing was not performed. In-game owner feel acceptance remains
open. No visual changes, export, merge, production deployment, or owner-process
restart was performed. Reload the game to use the new simulation.
