# First race loading on creator tracks

The [November 19 follow-up](GENERAL_RACE_LOADING_FOLLOWUP.md) measures the next three changes against both this implementation and the original baseline.

2026-11-18

Each sample starts a new desktop game with an empty player profile and immediately opens a race on the selected creator document. All runs installed the stock Rally, built the track on first entry and revealed the race at simulation tick zero with the full 360-tick countdown. The benchmark also retries and re-enters the same race.

## Time from Race to countdown

| Creator track | Before | After | Reduction | Final observations |
|---|---|---|---|---|
| Spline Circuit | 8.52 s | 6.79 s | 20.3% | 6.70 s, 6.87 s |
| Over and Under | 9.31 s | 7.41 s | 20.4% | 7.46 s, 7.36 s |
| Dust Cloud | 12.44 s | 10.75 s | 13.6% | 10.75 s, 10.75 s |

Two baseline and two final launches per track used opposite before/after order. Times are medians. Godot 4.7.2 ran on Windows with an RTX 3090, Compatibility, a 1280 × 720 window and dummy audio. Operating-system file caches and graphics-driver caches persisted. These are source-checkout, offline timings. The track was selected and compiled before the tap. Document compilation is recorded separately in the measurements. Network ticket time and physical Android performance remain unmeasured.

## Changes and individual measurements

| Area | Implementation | Observed impact |
|---|---|---|
| Race dependencies | Load Daily validation, finish/rating work, editor return and Night preparation on demand. | A cold coordinator load stopped retaining four probed scripts. Three-process medians were 8.04 s before and 7.75 s after. This isolated load starts with fewer dependencies resident than an actual race tap. |
| World lookup and ground data | Start source verification in parallel on an empty world-cache directory. Reuse compiled road sections, road support and the immutable Desert height field. A changed piece invalidates its topology. | The staged Spline lookup fell from 692 ms to roughly 2 ms. Giving the Dust Cloud worker its own scratch state over the existing 47,424-cell height field took 0.02 ms versus 67.8 ms to recreate it. |
| Road worker and renderer | Use a dedicated numeric road builder. Once a complete world miss is known, load the scenery renderer on the main thread while the worker produces road arrays. | Isolating the worker initially shifted renderer cost later. Overlapping it then saved 0.49 s on Spline Circuit in a two-run-per-version comparison, 0.70 s on Over and Under and 0.76 s on Dust Cloud in single pairs. |
| Road arrays | Pass unindexed sections directly into normalization. Indexed sections still expand. The existing native splitter partitions the final triangles. | Replaying the removed copy on actual unindexed output took 35.6 ms for 159,657 Spline vertices and 52.3 ms for 199,167 Over and Under vertices. The direct handoffs took under 0.04 ms. Dust Cloud’s final road parts were indexed. |
| Scenery chunks | Copy original packed attribute streams and remap LOD indices on the worker. Upload eligible final chunks once. Adaptive families retain their original full drawable. | The same 8,192-triangle fixture produced 32 chunks. Median partition and upload time fell from 57.2 to 30.1 ms across 24 builds per implementation. |
| HUD | Build the pause drawer and tuning controls on demand. Keep the pause script loaded. | The production HUD opened with 52 descendant nodes versus 151. Eight isolated constructions measured 11.2 to 2.9 ms median. On first use the drawer took 6.9 ms to construct. An earlier candidate loaded its script on the first press and took 645 ms. |
| World graphics | Wait directly for the next real draw after a batch submission. Draw eligible distant static groups during the covered effect frames. Join all draws before reveal. | The covered-draw fixture took 2 to 1 process frames per submission, 16.7 to 8.3 ms median. Near geometry and spatial-lighting contexts retain ordered preparation. |
| Wheel effects | Keep the first cold proxy alone, then submit up to four real emitters in the same family together. The scheduler lives outside the stock vehicle asset dependency set. | The first cold Pine test fell from 28 draws to 9 for the same 28 emitters. Across all theme and reuse cases, 312 emissions took 93 draws versus 117. The already-pooled Desert case took 8 versus 7. |

An effects prototype invalidated the stock car fingerprint and rebuilt the car. Moving its scheduler into the race code restored the stock asset hit on every baseline and final timing run. The component measurements use different fixtures, and several stages overlap. Adding their savings would overstate the end-to-end gain.

## Time from App load through the first countdown

| Creator track | Before | After |
|---|---|---|
| Spline Circuit | 12.54 s | 10.68 s |
| Over and Under | 13.46 s | 11.29 s |
| Dust Cloud | 16.61 s | 14.66 s |

This clock starts before loading the App scene and includes the menu, track compilation and entry. Engine process startup precedes the clock. The per-run data also contains time to menu readiness.

## Remaining time on the final build

| Measured interval (seconds) | Spline Circuit | Over and Under | Dust Cloud |
|---|---|---|---|
| Tap to ground preparation | 2.89 | 2.87 | 3.08 |
| Ground support and checkpoints | 0.33 | 0.16 | 0.21 |
| Road worker | 1.08 | 1.14 | 4.82 |
| World assembly | 1.14 | 1.71 | 1.07 |
| Covered world graphics | 0.49 | 0.56 | 0.47 |
| Covered effects | 0.16 | 0.21 | 0.20 |

The intervals above omit some setup and installation work. The measurements file includes those intervals. The tap-to-ground interval already consumes much of the three-second budget. On Dust Cloud, road preparation alone exceeds it.

## Correctness and first use

All 563 road surfaces and 836 world mesh instances matched across Pine, Desert, Winter, Storm and Night City. The comparison covered ordered mesh arrays, tile keys, LOD index packets, bounds, transforms, layers and shadow modes. It caught a bounds discrepancy in a candidate, which was corrected before the final measurements.

The timed baseline and final runs passed all 192 actual-App assertions. All 606 live production scripts parsed. Separate suites passed 72 driving checks, 62 editor-practice checks, 98 Daily-overlap checks, 37 shared-geometry checks, 45 graphics-group checks, 71 cooperative-chunk checks and 41 editor-stream checks. Cross-process world-cache write/read passed 98 and 99 checks. Both desktop renderers passed the 840 effect checks. Isolated menu playback passed ten headless checks, including the dependency split between menu audio and race simulation. The saved first-lap runs completed with zero contacts.

| Implementation | Renderer | Biome | Laps | Worst driving frame (ms) | New draw pipelines |
|---|---|---|---|---|---|
| Original | Compatibility | pine | 1 | 16.8 | 0 |
| Original | desktop Mobile | desert | 1 | 17.9 | 1 |
| Revised | Compatibility | pine | 1 | 10.0 | 0 |
| Revised | desktop Mobile | desert | 1 | 11.5 | 1 |

The older Daily App test fails its entry assertion with both the task-start and revised coordinator. Its fake overrides an App method that the coordinator no longer calls. The Daily overlap test exercises successful and rejected responses on the current route. The historical emitter-signature suite had the same 10 failures in 139 checks on the original and final source. The standalone disk-cache test also reported 20 live objects and eight resources at shutdown in both versions. Standalone pause and audio tests passed their assertions with shutdown resource diagnostics. One revised Compatibility lap also reported two objects and one resource during shutdown. End-to-end race measurements completed cleanly.

## Reproduction

Run the existing profiler once per version and track, setting APPDATA and LOCALAPPDATA to new temporary directories for each launch and BMT_LOADING_OUTPUT to the output JSON path. Use the same desktop renderer and alternate version order. The profiler supports other creator document paths.

```powershell
& $godot --path game --rendering-method gl_compatibility --audio-driver Dummy --script res://tests/profile_loading_fixes.gd -- --creator=res://tests/fixtures/spline_circuit.json
```

Per-run results, component samples, renderer counters and mesh comparison counts are in the [measurement data](evidence/general-race-loading/measurements.json).
