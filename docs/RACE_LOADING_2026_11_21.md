# Race loading, 21 November 2026

The total wait across first visits to all 32 shipped tracks fell **81.5% on Compatibility** and **67.0% on desktop Vulkan**. With a fresh game process for every race, six shipped tracks improved by 33.4% and 38.6% in aggregate. The unbundled custom circuit improved by 10.9% and 9.8% on its first load.

## Scope and clock

RL01 measures the time from the Race action in the track browser until the loading screen closes on a fully prepared race. RL02 preserves the renderer's scenery, interactive props and driving rules. RL03 covers edited tracks, cancellation and repeat entry. The requested reduction is 40%.

The benchmark starts a new Godot process with an empty private game profile for each sample. It uses the actual App, a stock Rally (internal ID `compact`), a 1280 × 720 window and a private offline race with five laps. It checks the selected car, completed preparation, simulation tick zero, all 360 countdown ticks, re-entry and retry. It also records App startup and the track's compilation time separately. Track selection, network downloads and server ticket latency are outside the measured button-to-countdown interval.

The original and revised checkouts use the same model inputs and a valid prepared stock car. The task-start workspace briefly had a stale prepared car during concurrent vehicle work. Its slower procedural fallback is excluded from both sides of the timing comparison. Source-mode tests ran on Windows with the pinned Godot 4.7.2 and an NVIDIA GeForce RTX 3090. Desktop Mobile uses Vulkan. Physical Android testing was not performed.

The desktop also ran another graphics application during part of the trials. That produced visible variation in both builds. For example, one covered Night draw-preparation sequence took 8.71 seconds. The data includes every reported sample and its startup time so this variation is visible.

## Full catalog session

This run opened each of the 32 shipped tracks once, in the same order on both builds. Both sessions began with a fresh game profile. The first load includes race-feature initialization. Each time below sums the Race-button-to-countdown intervals over the session. Track selection, time spent driving and menu navigation are excluded.

| Renderer | Original total | Revised total | Reduction | Tracks at or above 40% |
|---|---:|---:|---:|---:|
| Compatibility | 198.5 s | 36.8 s | **81.5%** | 32/32 |
| Desktop Mobile (Vulkan) | 494.5 s | 163.1 s | **67.0%** | 30/32 |

The median track load went from 5.50 to 0.91 seconds on Compatibility and from 14.97 to 4.16 seconds on Vulkan. Compatibility ran the original build first. Vulkan ran the revised build first. Each build completed 97 race and session checks per renderer.

This is one complete session per build and renderer. The fresh-process trials below repeat individual tracks three times, which separately measures the first Race press after launching the application.

## Button-to-countdown measurements

Each cell gives the median original and revised seconds from three fresh launches. Run order alternates. The six shipped tracks have equal weight in the total.

| Track | Compatibility | Reduction | Desktop Mobile (Vulkan) | Reduction |
|---|---:|---:|---:|---:|
| Over and under | 7.57 → 5.46 s | 27.9% | 9.40 → 5.63 s | 40.0% |
| Dust cloud | 8.76 → 3.51 s | 60.0% | 12.43 → 5.90 s | 52.6% |
| Underpass | 13.24 → 12.42 s | 6.2% | 12.68 → 7.19 s | 43.3% |
| Slippery | 7.15 → 4.28 s | 40.2% | 9.43 → 7.09 s | 24.8% |
| Stormy slalom | 5.86 → 3.42 s | 41.7% | 8.31 → 5.68 s | 31.7% |
| Native Ellipse | 6.11 → 3.33 s | 45.6% | 8.14 → 5.60 s | 31.2% |
| Custom Spline Circuit | 6.10 → 5.44 s | 10.9% | 8.47 → 7.65 s | 9.8% |
| **Six shipped tracks combined** | 48.69 → 32.41 s | 33.4% | 60.39 → 37.09 s | 38.6% |

The combined row sums the six per-track median times. The custom fixture was first compiled in this session and had no prepared world. It is shown separately.

Across the 18 fresh launches per build and renderer on shipped tracks, median App startup went from 3.21 to 3.09 seconds on Compatibility and from 3.15 to 3.18 seconds on Vulkan. Same-track re-entry went from 0.47 to 0.46 seconds on Compatibility and from 0.63 to 0.74 seconds on Vulkan. Median retry time stayed between 12 and 15 milliseconds.

A second experiment opens Storm Quarry first, then times the first entry on a different track in the same App session. Each case below has one matched pair per renderer.

| Next track | Compatibility | Reduction | Desktop Mobile (Vulkan) | Reduction |
|---|---:|---:|---:|---:|
| Underpass | 3.13 → 5.49 s | -75.4% | 4.27 → 9.50 s | -122.7% |
| Dust cloud | 6.97 → 0.97 s | 86.2% | 8.63 → 2.98 s | 65.5% |
| Custom Spline Circuit | 2.73 → 3.36 s | -23.2% | 3.67 → 5.04 s | -37.2% |

The revised Underpass sample was repeated after fixing checkpoint reuse on second-race entry. The table compares that later sample with the original timing. An earlier revision took 1.94 seconds on Compatibility and 2.46 seconds on Vulkan. The corrected sample took 5.49 and 9.50 seconds while another graphics workload was active.

The custom circuit took 0.63 seconds longer on Compatibility and 1.37 seconds longer on Vulkan when it followed Storm Quarry. A shipped first race now bypasses the procedural scenery builder. Its first use can therefore move to the first custom race. This comparison has one matched pair per renderer.

The installed set contains 130 resources totaling 138,032,794 bytes (131.6 MiB), including both renderer material sets and the checkpoint layouts. This is the on-disk resource size. APK download size was not measured. Individual timings, startup and same-track re-entry times, retries and pixel measurements are in the [measurement data](evidence/race-loading-2026-11-21/measurements.json).

## Implementation

- **RL01.** The 26 locally bundled creator documents and six native tracks have prepared scenery. The package stores common meshes per track and separate scene/material data for Compatibility and Mobile. Mesh and texture reads start under the loading screen. The engine initializes shaders and materials on the main thread. The existing bounded world cache installs fresh nodes and run-owned mutable instance buffers.
- **RL01 and RL02.** The numeric checkpoint layouts use the existing validated checkpoint format. Their key covers the compiled grid, route, widths, kerbs, rule versions and geometric metadata. The package records its baking platform and architecture. A mismatch uses the normal gate builder. The numeric file contains no running race state.
- **RL02.** Installation checks the renderer, engine, compiled content, actual geometry, visual versions, palette and graphics options. A source fingerprint covers the scenery generators, checkpoint code, native geometry libraries, shaders and texture inputs. The offline build writes this fingerprint into the export identity. The online attempt retains its own content hash, ticket and rules.
- **RL03.** The procedural race path skips the editor's per-section reuse accounting and keeps the same ordered road mesh and metadata. Numeric bridge and Winter placement code can run before the rendering helpers load. Scenery, biome ambience and pause/settings construction load when needed. RAM and local disk caches still serve repeat visits. Cancellation releases speculative mesh reads and respects navigation and account changes.

Core changes are in `game/core/app.gd`, `game/core/features/race.gd`, `game/core/game.gd`, `game/race/bundled_*.gd`, `game/race/*preparation.gd`, `game/race/checkpoint_layout_cache.gd`, `game/track/prepared*_*.gd`, `game/track/native_track*.gd`, `game/track/creator_road_geometry.gd`, the bridge, winter and prop helpers, and the road preparation and track-cache files in `game/editor`. Generated resources are in `game/race/baked_worlds/`. The generator and source-build identity are in `scripts/bake_race_worlds.py` and `scripts/build_identity.ps1`.

## Scenery and gameplay verification

| Check | Result |
|---|---|
| Installed versus freshly generated scenery | All 32 tracks on each renderer matched the node, mesh, material, texture and instance signatures and the dynamic prop and tyre counts. |
| Exact 640 × 480 render comparison | 28 of 32 images matched byte for byte on Compatibility and 26 of 32 on Vulkan. All 64 original-versus-original controls matched. |
| Checkpoint bake | All 32 encoded payloads decoded byte for byte to the freshly computed gate layout, including notice approaches and route layers. |
| Cooperative installation and graphics | All five biome geometry comparisons and 45 render-bucket checks passed. |
| Driving | 72 driving checks passed. The native Pine first lap passed 12 checks, recorded 2,641 driving frames and created zero new draw pipelines. |
| Race lifecycle | 18 cold job/cancellation, 25 ticket/road overlap and 17 native pause-menu checks passed. |
| Custom roads | 20 checks across five biomes matched the full ordered packet, metadata and identity. The race path made zero calls to the editor's section cache. |
| Interactive props | All 48 breakable-prop checks passed. The burning-barrel test reproduced the same Forklift toppling assertion on the original and revised sources, with 56 of 57 checks passing on each. |

The image comparison retains its strict pixel-equality assertion. Four Desert tracks on Compatibility differed at three to seven of 307,200 pixels. On Vulkan, Easy Night differed at 1,424 pixels by one channel level. Each of the other five differing views had at most five changed pixels. The largest single-channel differences were 129 on Compatibility and 67 on Vulkan, each in a three-pixel Desert image difference. These comparisons cover the sampled view.

The images below show both rendering paths at the same camera position.

| Track and renderer | Procedural | Installed |
|---|---|---|
| Dust Cloud, Compatibility | [Original frame](evidence/race-loading-2026-11-21/dust-cloud-procedural.png) | [Revised frame](evidence/race-loading-2026-11-21/dust-cloud-installed.png) |
| Easy Night, Vulkan | [Original frame](evidence/race-loading-2026-11-21/easy-night-procedural.png) | [Revised frame](evidence/race-loading-2026-11-21/easy-night-installed.png) |

The separate image-capture run differed at one pixel on Dust Cloud and at 3,703 pixels on Easy Night. The maximum Easy Night difference was two levels on a 0–255 channel. A separate Vulkan Ellipse repeat also differed at 2,741 pixels by up to three levels. Each corresponding mesh and material comparison passed.

The all-track comparison ran 289 assertions on Compatibility with four image failures, and 324 on Vulkan with six image failures. The Vulkan pass also included per-track checkpoint restores and cancellation. The separate numeric round trip covered all tracks independently. The direct comparison, pause and first-lap harnesses reported engine resource warnings during shutdown. A separate standalone control isolated shader-resource leaks from threaded scene loading. The shipped background reader handles meshes and textures, and the final App benchmarks were checked for shutdown warnings.

Final live App entry, re-entry and retry passed 16 checks on Compatibility and 16 on Vulkan. Both first entries used the installed world and numeric gates. The 84 fresh-process timing runs finished without engine shutdown warnings.

The broad parser also included 2,422 production and test scripts. Two historical test helpers failed to parse on both the task-start sources and the revised workspace. They were `profile_editor_phases.gd` and `test_daily_event_install.gd`. The final production-only parser passed all 619 scripts. The rebuild check decompressed all 130 installed resources and verified the catalog against 32 compiled tracks and 222 source inputs.

One live run also observed an incomplete generated build identity during concurrent asset work. A subsequent regeneration restored the build and project versions. The identity writer now stops on incomplete input. Eight isolated checks covered export fingerprints, changed or missing inputs, and retention of the last valid identity. A source-stripped Godot fixture selected the installed data for a matching export fingerprint and rejected a stale one. All 130 installed files matched the measured checkout byte for byte. A final export-identity guard and a relative test-script path were verified separately. The older general identity fixture fails on a missing checkpoint dependency on both versions.

## Reproduction

Use two imported project directories with the same valid stock car. The benchmark runs the same timing script against both projects. A native Compatibility smoke test of the published command passed all 16 checks on each build. From the repository root, the following PowerShell commands use the installed engine.

```powershell
$engine = 'C:/apps/Godot 4.7.2/Godot_v4.7.2-stable_win64_console.exe'
python scripts/bake_race_worlds.py --godot $engine --check
python scripts/benchmark_race_loading.py --godot $engine --baseline 'build/race-ready-20261121/base/game' --candidate 'build/race-ready-20261121/candidate/game' --result 'build/race-benchmark/results.json'
python scripts/benchmark_race_loading.py --godot $engine --baseline 'build/race-ready-20261121/base/game' --candidate 'build/race-ready-20261121/candidate/game' --catalog --samples 1 --result 'build/race-benchmark/catalog.json'
& $engine --path game --headless --script res://tests/test_race_road_packets.gd
& $engine --path game --headless --script res://tests/test_editor_shipping_parse.gd
& $engine --path game --rendering-method gl_compatibility --script res://tests/test_bundled_race_worlds.gd
& $engine --path game --rendering-method mobile --script res://tests/test_bundled_race_worlds.gd
```

Run `python scripts/bake_race_worlds.py --godot $engine` to regenerate the resources. It builds the original worlds independently on both renderers, compares immutable mesh values before sharing them, verifies the checkpoint round trip, and stages the generated files before replacing the installed assets. The package uses Godot's compressed resource format. Its 256 KiB blocks decompress to the original saved scene bytes.

The local review checkpoint is `build/race-ready-20261121/race-loading.bundle`. It contains the task-start sources, scoped changes, resources and measurements. Run `git bundle verify build/race-ready-20261121/race-loading.bundle` to verify it.
