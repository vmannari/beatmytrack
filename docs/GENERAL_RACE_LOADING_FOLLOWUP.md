# First race entry on an unprepared creator track

November 19, 2026

First entry now takes **6.15 s on Spline Circuit, 6.36 s on Over and Under, and 7.51 s on Dust Cloud** in the comparison with the original game. That saves 27–37% of the time from pressing Race to seeing the full countdown. Reaching 50% requires another 1.51–1.96 s depending on the track. The render comparisons cover five biomes.

## Matched desktop measurements

| Track | Original | Current | Cumulative reduction | Further saving needed for 50% |
|---|---:|---:|---:|---:|
| Spline Circuit | 8.36 s | 6.15 s | 26.5% | 1.96 s |
| Over and Under | 9.37 s | 6.36 s | 32.1% | 1.67 s |
| Dust Cloud | 12.00 s | 7.51 s | 37.4% | 1.51 s |

An independent session compared the game immediately before these changes with the same final build. It measured 8.90 → 7.00 s on Spline Circuit (21.3%), 8.34 → 7.57 s on Over and Under (9.1%) and 12.12 → 8.97 s on Dust Cloud (26.0%). Desktop timings varied between sessions. Each row uses the median of two fresh launches per version, alternated in opposite order. The percentages compare runs within the same session.

Both sessions used Godot 4.7.2 on Windows, RTX 3090, Compatibility at 1280 × 720 and dummy audio. Each game process started offline with an empty player profile, no world or road artifact, and no menu dwell. Track selection and document compilation preceded the tap. OS and graphics-driver file caches persisted. The comparisons pin the same stock Rally asset because concurrent vehicle work had invalidated the earlier shared asset. Every timed run verified a stock car base hit, a newly built track, tick zero, the full 360-tick countdown, retry and re-entry. The 24 launches passed all 384 assertions. A separate run using the current live checkout and its own stock asset passed 16 checks.

## What changed

| Requirement | Implementation | Measured effect |
|---|---|---|
| RLE01 — overlap cold race setup | After the loading screen appears, start ground support and checkpoints on an owned worker. Let that worker continue into road preparation while the main thread loads the race coordinator, game scene and renderer. Load biome-specific weather effects when that biome needs them. | With only this stage enabled, single fresh starts took 6.04, 6.58 and 10.57 s on Spline, Over and Dust. Staged control medians were 7.25, 8.53 and 10.79 s. Dust remained dominated by road work. |
| RLE02 — accelerate numeric road generation | Skip exact polygon subtraction when a separating axis proves there is a gap. Reuse repeated blend queries within each piece. Emit eligible shoulders directly into packed arrays, in parallel with road merging on machines with at least four logical processors. | Fresh CPU preparation for the same fixtures took 997 → 966 ms, 1,149 → 909 ms and 4,631 → 3,207 ms. Dust saved 1.42 s here. |
| RLE03 — reduce world installation work | Build the road and paint masks on a worker while terrain is assembled. Share immutable road materials within a race build. Pack eligible small mesh sections from their encoded vertex bytes. Winter and Night City retain their existing material ownership. | First cooperative road installation took 708 → 304 ms for 43 Spline sections, 775 → 300 ms for 67 Over and Under sections and 303 → 224 ms for 182 Dust sections. The isolated install test measures the road upload path. Mask preparation was verified separately for pixel equality. |

Component measurements overlap in an actual race. The isolated numeric and first-install figures are single before/after observations per fixture. The raw file also records two repeat installations, all staged observations and time from App loading through the first countdown. The early launch gives existing selected-track work, save-time bakes and possible disk-world restores priority. An existing manifest in the world-cache directory conservatively selects the normal lookup path.

## Appearance and driving

On both Compatibility and desktop Vulkan Mobile, all 563 road sections and 836 world mesh instances matched the previous implementation across Pine, Desert, Winter, Storm and Night City. The comparison included ordered road vertices, section identities, mesh arrays, distance-level indices, transforms, bounds, shadow flags, material shader parameters and generated mask texture data. It passed with both direct construction and cooperative race construction.

On each renderer, repeat renders of the controls matched pixel-for-pixel. At 960 × 540, Pine matched the revised game exactly on both. Desert, Storm and Night City differed by at most two pixels per view. Winter had the largest difference, with 32 of 518,400 pixels changed on each renderer. On Compatibility, four of those pixels differed by more than four channel levels out of 255. On desktop Mobile, seven did. The pictures below are from the cooperative Compatibility build.

| Scene | Before | After |
|---|---|---|
| Dust Cloud | [Original view](evidence/general-race-loading/2026-11-19/desert-before.png) | [Revised view](evidence/general-race-loading/2026-11-19/desert-after.png) |
| Winter | [Original view](evidence/general-race-loading/2026-11-19/winter-before.png) | [Revised view](evidence/general-race-loading/2026-11-19/winter-after.png) |

The final game completed its first AI lap with zero contacts in Pine on Compatibility and Desert on desktop Mobile. The maximum observed driving frame was 131.0 → 100.4 ms in Pine and 10.7 → 9.8 ms in Desert. Pine saw zero new draw pipelines and Desert saw one on both versions. These single laps do not establish an FPS improvement.

The live checkout passed 18 worker lifecycle checks, 25 ticket and cancellation checks, and parsed 608 production scripts. Additional suites passed 115 native road checks, 72 driving checks, 98 Daily overlap checks, 37 shared geometry checks, 12 vertex-packing checks, 11 menu audio dependency checks and 7 worker ownership checks. A fresh-process App restore passed 19 checks after a 16-check write run and loaded the verified world without loading the scenery builder. The standalone disk-cache reader passed 127 checks and reported 20 live objects and eight resources during engine shutdown. The control Compatibility lap also reported shutdown resources. Initial private lap runs with a missing fixture and timing attempts with a stale stock car asset were excluded and repeated with valid inputs.

The Windows x86-64, Android ARM64 and Android x86-64 native libraries were rebuilt. All loadable segments in both Android libraries have 16 KiB alignment. Physical Android performance, live network latency and player visual acceptance remain unmeasured.

## Remaining time

A separate instrumented launch of each track put **1.50–1.90 s between pressing Race and starting the first CPU worker**. The loading screen was already visible at 0.02 s. On Spline Circuit and Over and Under, the road worker finished before the race coordinator entered the game. Their next opportunity is the synchronous dependency loading before worker launch, followed by renderer initialization and world installation. On Dust Cloud the game reached ground setup at 4.21 s and waited until 7.03 s for the road packet. Further gains there also require shortening the remaining numeric road work or installing completed sections earlier. These intervals describe individual traces and overlap with other work.

## Sources and reproduction

Runtime changes are in `core/app.gd`, `core/features/race.gd`, `core/features/selected_track.gd`, `core/game.gd`, `ui/race_loading.gd`, `race/cold_race_preparation.gd`, `race/road_ticket_overlap.gd`, `race/race_ground_preparation.gd`, `track/prepared_world_disk_cache.gd`, `track/creator_road_geometry.gd`, `track/native_track_visual.gd`, `editor/creator_preview_masks.gd` and `rendering/mesh_vertex_packing.gd` under `game/`. Native changes are in `native/track_geometry/road_geometry.hpp`, `track_geometry.cpp` and the three libraries and descriptor under `game/platform/track_geometry/`. Verification changes are in `game/tests/test_cold_race_preparation.gd`, `test_race_ticket_road_overlap.gd` and `profile_creator_road_install.gd`.

The comparison used the private checkout runners `closing.py end`, `closing.py micro`, `closing.py laps`, `matched.py compare`, `matched.py restore`, `last_views.py`, `cooperative.py` and `phases.py` in `build/race-entry-20261119b/`. The source and native changes are captured in the [verified task checkpoint](../build/race-entry-20261119b/race-loading.bundle), commit `621aed974d09d756085ae9555df61a8f62af9a22`. Individual samples, renderer comparisons, lap results, test summaries and library hashes are in the [measurement data](evidence/general-race-loading/2026-11-19/measurements.json).

To reproduce an entry measurement, set `APPDATA` and `LOCALAPPDATA` to fresh private directories and `BMT_LOADING_OUTPUT` to a writable JSON filename for each launch. Repeat the first two commands for each fixture.

```powershell
& $godot --path game --rendering-method gl_compatibility --audio-driver Dummy --script res://tests/profile_loading_fixes.gd -- --creator=res://tests/fixtures/spline_circuit.json
& $godot --path game --rendering-method gl_compatibility --audio-driver Dummy --script res://tests/profile_creator_road_install.gd -- --fixture=spline_circuit
& $godot --path game --headless --script res://tests/test_cold_race_preparation.gd
& $godot --path game --headless --script res://tests/test_race_ticket_road_overlap.gd
```
