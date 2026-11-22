# Further road and checkpoint preparation optimisation — 17 November 2026

Applied a second optimisation pass while retaining exact road geometry and checkpoint behaviour. It accelerates the complete coverage search and the remaining asphalt boundary probes, building on [the preceding pass](ROAD_CHECKPOINT_EFFICIENCY_2026_11_17.md).

## Requirements and source scope

| ID | Requirement | Implementation |
| --- | --- | --- |
| RQO01 | Reduce checkpoint coverage cost without changing accepted road spans | Optional native port of the complete `RoadGateCoverage.spans` calculation: identical whole-map sampling, polygon candidates, float-vector/double-scalar arithmetic, interval merging and separate ground/deck inputs. |
| RQO02 | Reduce road boundary preparation while keeping its appearance | Native generation of the same boundary segments, using the original engine containment tests, winding/miter values, bridge callback and editor tile selection. Existing rounded-lip emission and materials remain unchanged. |
| RQO03 | Preserve integration, overrides and fallback behaviour | Stateless coverage over supplied arrays/bins; job-local decoded floor data; numeric segments returned before any emission. Custom support scripts retain their `on_floor` dispatch. Unsupported or ambiguous zero-boundary results use the original script algorithm. |
| RQO04 | Provide reproducible evidence and a reversible result | Independent task-start source oracles, exact layouts/mesh arrays/pixels, pinned desktop and Android builds, source fences, private Git checkpoint and standard retention. |

Production edits are limited to `game/race/road_gate_coverage.gd`, `game/track/geometry_acceleration.gd`, `game/track/native_track_visual.gd`, `native/track_geometry/track_geometry.cpp`, new `road_queries.hpp`, native provenance, the extension descriptor and three native libraries. Three focused test/observer scripts, two experiment runners, a private-checkpoint helper, this report and marked status entries accompany them. Compiler/race rules, authored roads, shaders, vehicle assets and retained cache limits are unchanged by this task.

## Measurements

The first complete paired comparison with this task's starting implementation measured Star checkpoint preparation at **1.092→0.684 s (37.3% less)**. The final qualified comparison measured **1.300→0.835 s (35.8% less)** and reversed Star **1.545→0.907 s (41.3% less)**. All encoded layouts remain byte-exact, including gate order, width, layer, notice reach and protected cells. Other supported fixtures include Silmukka, Dust cloud, Over and under, Knot, and uniform/variable-width closed splines.

The final direct query benchmark on Star measures 204 coverage queries at **342.9→78.1 ms (77.2% less)** and complete asphalt boundary emission at **537.0→171.9 ms (68.0% less)**. The seven-fixture query test retains every paired result; the smaller Underpass edge sample increases from 42.8 to 44.3 ms. Improvements are not claimed to be uniform across every track or call.

Full road-array comparisons in the first complete pass measure Pine **3.441→2.993 s**, Storm **3.267→2.769 s** and Night city **3.236→3.001 s**, roughly **7–15% less**. The later final mesh check also remains exact. Desert and Winter road generation do not use the asphalt boundary port; their variable paired measurements are not attributed to it.

A separate comparison against the independently retained implementation from before both optimisation rounds measures Star **3.163→0.745 s**. The final-library repeat measures **3.364→0.822 s (75.6% less)**, with all 686 checks passing. These cumulative checkpoint measurements are distinct from whole-race entry.

The stable private App samples with this feature disabled/enabled measure fresh Compatibility race entry **11.494→10.867 s**, about **5.5% less overall**. They retain current prepared-car acceptance, five laps, tick zero, full countdown, re-entry and retry. Desktop Mobile entry with the feature enabled is 12.583 s; repeat entries are 324/565 ms and retries approximately 12–13 ms. The first disabled sample took 22.148 s and also doubled unrelated script-load costs; it is retained as an outlier, not used to claim a 50% improvement. All App timings are single local desktop samples, not phone guarantees.

Detailed instrumentation has additional overhead and noise: one aggregate road total increased 3.780→4.316 s while its targeted boundary stage fell 565→221 ms and coverage fell 617→162 ms; unchanged piece/shoulder stages also became slower. Therefore those aggregate samples are not treated as a total loading improvement. Raw measurements and receipts are retained rather than selecting only favourable runs.

The original **50% whole-loading target remains open**. Further large gains require work on the full road-piece/shoulder pipeline, race script/resource dependencies and preparation before first rendering. The separately demonstrated prepared-world package approach remains described in [the earlier loading plan](LOADING_50_PERCENT_PLAN_2026_11_17.md).

## Verification and commands

Pinned engine: `4.7.2.stable.official.ed1daf0bf`. Tests use private profile directories, disabled network configuration and Dummy audio. `validation.json` and individual receipts record actual commands, exit codes, diagnostics and source changes.

Completed checks include:

- **2,497/0** direct query checks: seven fixtures, exact independent source polygons/bins, random/grid/axis cases, bridge layers, geometry mutation, custom support override, complete boundary streams and selected/empty editor tiles.
- **710/0** complete checkpoint-layout comparisons against this task's starting sources, including reversed starts and existing script fallback. The separate cumulative original comparison passes **686/0**.
- **25,973/0** road mesh/corner/batch checks across all five themes and overlapping bridges, including complete positions, normals, colours, UVs and indices.
- Existing checkpoint rules **266/0**, hairpin shortcuts/recovery **65/0**, bridge-layer races **259/0**, road cache **90/0**, driving **72/0** and Knot warnings **252/0**.
- Stable private actual App **16/0 per desktop renderer**; exact scene/material signatures and native road pixels **3/0 per renderer**. [Compatibility original](evidence/road-query-optimization-2026-11-17/views/gl_compatibility/storm-star-original.png) / [native](evidence/road-query-optimization-2026-11-17/views/gl_compatibility/storm-star-device.png), [desktop Mobile original](evidence/road-query-optimization-2026-11-17/views/mobile/storm-star-original.png) / [native](evidence/road-query-optimization-2026-11-17/views/mobile/storm-star-device.png). PNG bytes are identical within each matched pair.
- Shipping parser **592/0** in the first stable live check. The final check parses **598/0** but its source fence rejects one concurrent input; final live App attempts also retain the source changes described below. Task-only source/native fences remain exact. All receipts are retained in `validation.json`.

Representative actual commands:

```powershell
python scripts/road_query_optimization_2026_11_17.py prepare
python scripts/road_query_candidate_2026_11_17.py native
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action BuildTrackGeometry -NativePlatform all
python scripts/road_query_optimization_2026_11_17.py queries-qualified res://tests/test_road_query_optimization_2026_11_17.gd --headless --profile road-query-qualified
python scripts/road_query_optimization_2026_11_17.py layouts-qualified res://tests/test_road_checkpoint_efficiency_2026_11_17.gd --headless --profile road-query-layouts-qualified -- --fixtures=star_spline_lap,silmukka,dust_cloud,over_and_under,knot --reversed
python scripts/road_query_optimization_2026_11_17.py meshes-final res://tests/test_road_geometry_efficiency_2026_11_17.gd --headless --profile road-query-meshes-final
python scripts/road_query_optimization_2026_11_17.py app-qualified res://tests/profile_road_query_app_2026_11_17.gd --live --profile road-query-app-qualified -- --star --disable-world-cache --car=compact --theme=pine
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action CheckScript -ScriptPath res://race/road_gate_coverage.gd -QuickValidation
```

The comparison scripts use `BMT_QUERY_REFERENCE`, `BMT_ALGORITHM_REFERENCE` and `BMT_ROAD_REFERENCE` to point to the retained independent sources under `docs/evidence/road-query-optimization-2026-11-17/before/game/`. The cumulative comparison instead points to the preceding pass's original source archive. The App observer changes only this feature's flag after startup/fixture compilation, before timed race requests. `--queries-disabled` selects the original search/probe path; `--live` targets the actual workspace while retaining private saves. Preparation snapshots are disposable and refuse to overwrite an existing experiment.

## Corrections, build and acceptance limits

The added zero-width boundary cases exposed three signed-zero differences in the initial native result. The exact byte assertions remain unchanged. The final native path publishes only strictly positive spans and delegates ambiguous zero-boundary results to the original script; a zero raster seed that expands into a normal road remains accelerated. An interim broader seed fallback, original failed logs and byte differences remain retained. A custom support override test also verifies the original dynamic containment method is honoured.

The first live App passes 16/0 but its source fence rejects four concurrent UI edits (`app.gd`, Garage preloader/test and editor icon strip). A later 16/0 live run overlaps this task's native-build metadata regeneration and rejects `build_identity.gd` and `project.godot`. The frozen-library repeat again reaches 16/0 but rejects four further concurrent inputs. Those attempts are not qualified as stable whole-project App runs. The isolated App comparisons have unchanged source fences; the final task-only fence separately verifies all three applied runtime sources and native inputs/libraries. Concurrent work and generated build metadata are preserved and excluded from the scoped source patch.

Windows x86-64 and Android ARM64/x86-64 builds succeed with the existing pinned godot-cpp checkout, MinGW and NDK r28b, API 24, `-ffp-contract=off` and no fast-math. `native-build.json` records final source/library hashes; `llvm-readelf -lW` checks Android load segments at `0x4000` alignment. Earlier native generations and their measurements are retained. Build/ELF checks do not constitute device execution.

Physical-device testing was not performed. Owner appearance review, Android execution/loading/memory/frame acceptance and whole-loading targets remain. A new Godot process loads the rebuilt native library; already loaded generations retain safe script fallbacks. No owner saves/processes, live service, export, deployment or main-index operation is part of this task.

## Preservation

`publication.json` verifies the three runtime writes against exact task-start bytes. The final task-only fence covers those runtime files and compiled native inputs/libraries. `source-checkpoint.json`, `source.patch` and `build/road-query-optimization-2026-11-17/source-checkpoint.bundle` provide the reversible private checkpoint, including native rollback bytes and independent source oracles. Root staging/index changes are excluded. Standard `scripts/clean_build.ps1 -Apply` retention is applied with its receipt retained; no permanent task pin is added.
