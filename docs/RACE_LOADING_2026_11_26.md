# Race loading, 26 November 2026

The median track wait fell **47.3% on Compatibility** and **65.2% on desktop Vulkan** across the 32 shipped tracks. The 50% target was reached for the typical Vulkan track. Across a whole catalog session, total loading time fell **27.1%** and **49.3%** respectively.

## What the clock measures

RL50-1 targets a 50% reduction from pressing Race to the loading screen closing on a playable race. The control is the project at the start of this change, which already ships prepared scenery and checkpoint layouts for 32 tracks. The catalog test opens each track once in a single game process. The first race after launching the game, returning to the same circuit and restarting an attempt have separate measurements.

RL50-2 preserves the scenery, car, lighting, effects and countdown. RL50-3 covers selection changes, navigation, memory pressure and the procedural route for custom tracks.

The native tests use the Windows source project, Godot 4.7.2, a GeForce RTX 3090, a 1280 × 720 window, a fresh private profile and the stock Rally. The benchmark calls the same App action as the Race button, with a compiled track already selected. Compilation in the browser, app startup and network or ticket latency are outside that interval. The race installs its real world and effects before releasing input at simulation tick zero with all 360 countdown ticks and five laps. Track selection idle time is excluded from the catalog benchmark.

## Shipped catalog

| Renderer | Median track wait, before → after | Total wait for all 32, before → after | Tracks faster | Tracks with at least 50% less wait |
|---|---:|---:|---:|---:|
| Compatibility | 610 → 322 ms (47.3% shorter) | 21.88 → 15.96 s (27.1% shorter) | 31/32 | 8/32 |
| Desktop Vulkan | 1,176 → 409 ms (65.2% shorter) | 44.74 → 22.67 s (49.3% shorter) | 31/32 | 26/32 |

For each track, the benchmark takes its median across three first visits in separate catalog sessions. The median of those 32 track times gives the typical track. Total wait uses the median of the three session sums. Lonkero was the one slower track on each renderer, by 46 ms on Compatibility and 55 ms on Vulkan.

| Renderer | Original catalog sessions | Revised catalog sessions |
|---|---|---|
| Compatibility | 33.70, 21.81, 21.88 s | 16.18, 15.51, 15.96 s |
| Desktop Vulkan | 44.74, 42.51, 47.76 s | 23.54, 22.67, 22.46 s |

Both builds used forward, reverse, then forward track order. The original sessions ran while intermediate revisions were being tested. An additional original run next to the final forward run gave 23.77 → 16.18 s on Compatibility and 48.48 → 23.54 s on Vulkan. This extra forward control is recorded separately. Every primary session passed 97 checks and used all 32 packaged worlds and checkpoint layouts. Other graphics work ran on the desktop during part of testing. Initial exploratory Compatibility measurements ranged up to 50.48 seconds on the original build. The table uses matched project snapshots, a pinned backend and the same timing probes throughout. [Per-track measurements and process order](evidence/race-loading-2026-11-26/measurements.json).

## First race after launch

Each cell gives the time from the Race action to countdown in a fresh game process, original → revised. The three shipped tracks use the median of three launches per build. The combined row sums those medians. One additional matched pair on the custom track exercises procedural construction.

| Track | Compatibility | Desktop Vulkan |
|---|---:|---:|
| Dust Cloud | 2.75 → 2.46 s | 4.26 → 3.56 s |
| Native Ellipse | 2.59 → 2.24 s | 3.79 → 3.24 s |
| Underpass | 4.01 → 3.45 s | 4.52 → 3.80 s |
| **Three shipped tracks combined** | **9.36 → 8.15 s (12.9% shorter)** | **12.57 → 10.59 s (15.8% shorter)** |
| Custom Spline Circuit | 4.35 → 4.39 s | 5.82 → 5.71 s |

The first race still initializes the race coordinator, game scene and the driver's graphics state. In the first revised Vulkan Ellipse sample, initializing the coordinator and game resources took 0.60 and 0.72 seconds respectively. Across the shipped cases, median same-track re-entry went from 353 to 336 ms on Compatibility and from 366 to 387 ms on Vulkan. Median time for the first retry fell from 10.8 to 6.6 ms on Compatibility and 12.8 to 7.2 ms on Vulkan. All 40 fresh-process runs passed their 640 checks and logged clean exits.

A separate desktop Vulkan test selected Ellipse through the normal Free Race browser and pressed the actual Race button. On an immediate press, button-to-countdown improved from 3.86 to 3.46 seconds (10.3%). After four seconds viewing the selected card, it improved from 5.26 to 3.78 seconds (28.3%). Including selection and that dwell, the full route fell from 9.44 to 7.97 seconds. The largest frame during the settled detail fell from 715 to 529 ms. Each scenario has one fresh process per build.

## Implementation

- The package shares 68 generated shader programs across 420 scene references. Compatibility uses 33 distinct programs at 204 references and Vulkan uses 35 at 216 references. The 64 renderer-specific scenes still carry their own materials, uniforms and texture bindings. Across both renderers the installed resources decreased from 141,384,399 to 139,211,432 bytes, a saving of 2.07 MiB.
- A committed Race request retains the shader and script dependencies on the main thread, then dispatches the material scene and mesh reads while the game prepares the track and car. Immutable HUD textures can also load during first entry. A replacement loading screen can adopt the reads for the same track. A cancelled request drains outstanding engine work and releases its results.
- The game keeps recently used shader programs across track changes. Their CPU-side allowance is 64 programs and 8 MiB within the existing combined cache budget. Memory pressure releases them. Driver memory usage depends on the renderer.
- Formal races load the road authoring helpers only on paths that need them, prepare the active biome's ambience, and budget intermediate installation work by elapsed time. The numeric ground and checkpoint job can run alongside scene setup on later visits as well as on the first one. The car's audio bank also loads during ground preparation. Browsing a shipped track can prepare its checkpoints without initializing the editor road builder.
- During covered GPU preparation, ordinary static track meshes can share frames with the wheel effects. Completed leaves can be hidden while the other materials draw. Bridges, hazards and nodes with child lights keep their draw context. The full world draws before the countdown appears. The second clean-car pass through Night City's four local-light combinations expands the car's bounds after its finish changes. The first pass still covers the world.
- Desert roads use a two-pass in-place distance calculation. The terrain reaches its final height two metres from the road, which bounds the distance each grid cell needs to retain. The original and revised height arrays, including signed zeroes, and their bounds matched byte for byte on all four shipped Desert tracks.

## Verification

| Check | Result |
|---|---|
| Installed package | All 32 compiled track identities and 198 compressed resources passed the package check. All 64 renderer scenes matched their original stored geometry, materials, texture data and instance properties. |
| Worker eligibility | All 64 shipped scenes contain external shader references only. An additional 69 checks covered the older package format and a deliberately scene-local shader. The latter uses the synchronous scene loader and retains distinct shader instances. |
| Ownership and memory | Fourteen request, join, cancel, switch and memory-pressure cycles per desktop renderer completed with clean shutdowns. The memory suites passed 72 and 10 checks. |
| World and driving | All 54 draw-group checks, 72 driving checks, 18 cold-job checks, 25 ticket/road overlap checks and 20 procedural road-packet checks passed. |
| Biome audio and tools | All 1,113 checks across six ambience suites passed. Editor practice passed 62 checks, the handling tests passed 45, and the native pause menu passed 17. |
| Track selection | The selected-track workflow passed 62 checks. A metadata fixture waited for two retired methods on both builds. Pointing its test doubles at the current downloader and race coordinator made the same 29 assertions pass on both. |
| Desert field | All 600 reference-grid checks passed. Eight complete comparisons across the four shipped Desert circuits matched all original field and bounds bytes. |
| First lap | Pine on Vulkan passed 13 checks in 2,641 driving frames. Night City on Compatibility passed 12 checks in 2,638 frames. Both completed a lap with zero new draw pipelines and zero contacts. Their longest driving frames were 36.8 and 37.8 ms respectively. An initial offscreen run remained paused after losing focus. The repeat used the existing background-aware fixture to resume the game. |
| Native lighting | Compatibility passed 21 checks, including Night's weathered and clean light combinations, restored visibility and cancellation. The fixture logged a Garage coroutine diagnostic during teardown. |
| Native scenery | The paired Ellipse fixture passed strict pixel equality on Compatibility. In the final Vulkan check one 640 × 480 view differed at seven pixels by one channel level. An earlier revised run differed at 326 pixels by up to three levels, and the original package differed at 575 pixels by up to three levels. Both versions matched the second Ellipse view and all scene-structure comparisons. The dedicated comparison fixture reported retained resources on exit on both builds. |
| Production scripts | The final live production parser passed 636 scripts. An earlier integration pass exposed a type-inference failure in the concurrently edited sign-in code. The live App declares the result as a boolean. |

The timed build and the final package use the same 198 installed resources. After timing, the package writer gained a marker for future scenes with a local shader. The final reader checks for that marker when it already has the dependency list. All 64 shipped scenes still select the threaded path. Actual final-source Race entry, re-entry and retry passed 16 checks on each desktop renderer.

The Windows tests exercise the default Compatibility renderer and the desktop Mobile renderer using Vulkan. Physical Android timing and first-lap behavior are open. No Android device appeared in `adb devices -l`.

## Files and reproduction

Runtime changes are in `game/core/features/race.gd`, `game/core/game.gd`, `game/ui/playground_hud.gd`, `game/editor/editor_memory.gd`, `game/track/{desert_road_relief,night_render_preparation}.gd`, and `game/race/{bundled_race_world,bundled_world_request,selected_track_preparation,world_render_preparation}.gd`. The catalog, fallback marker, build identity and renderer assets are in `game/race/bundled_world_catalog.gd`, `game/race/synchronous_world_marker.tres`, `game/core/build_identity.gd` and `game/race/baked_worlds/`. The package writer and checks are in `scripts/bake_race_worlds.py` and `game/tests/`.

With the two project snapshots imported, the repository driver reproduces the catalog measurement. The custom circuit and fresh-launch cases use the same driver without `--catalog`.

```powershell
$engine = 'C:/apps/Godot 4.7.2/Godot_v4.7.2-stable_win64_console.exe'
$before = '.tmp/race-load-50-20261126/base/game'
$after = '.tmp/race-load-50-20261126/final3/game'
python scripts/benchmark_race_loading.py --godot $engine --baseline $before --candidate $after --catalog --samples 3 --result build/race-catalog-comparison.json
python scripts/benchmark_race_loading.py --godot $engine --baseline $before --candidate $after --samples 1 --tracks 'Dust cloud' 'Native Ellipse' 'Underpass' 'Custom Spline Circuit' --result build/race-first-comparison.json
python scripts/bake_race_worlds.py --godot $engine --check
& $engine --path game --headless --script res://tests/test_editor_shipping_parse.gd
& $engine --path game --headless --script res://tests/test_world_render_buckets.gd
& $engine --path game --headless --script res://tests/test_desert_relief_field.gd
& $engine --path game --headless --script res://tests/test_bundled_scene_dispatch.gd
& $engine --path game --headless --script res://tests/test_driving.gd
& $engine --path game --rendering-method gl_compatibility --script res://tests/test_night_render_preparation.gd
& $engine --path game --rendering-method mobile --script res://tests/test_loading_fixes_first_laps.gd -- --theme=pine --first-emission --resume-backgrounded-ai
```

The local review checkpoint is `build/race-loading-20261126/race-loading.bundle`. Its branches are `race-loading-before` and `race-loading-after`. They contain just the scoped sources, resources and evidence. The forward and reverse patch both reconstructed the expected tree in an isolated Git index.
