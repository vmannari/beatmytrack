# Track editor opening and placement

This comparison starts with the November 26 editor performance update already installed. The main comparison opens an already-selected document in a fresh App. Its timer starts at navigation, road confirmation or object placement. It stops after Godot draws the full updated world. For placement it also waits for validation and checks the exact recovery document on disk.

## Desktop measurements

| Draft and desktop renderer | Open editor | Add straight | Place object |
|---|---:|---:|---:|
| 78-piece Pine, Compatibility | 3,879 → 1,873 ms (51.7%) | 1,346 → 580 ms (56.9%) | 196 → 109 ms (44.4%) |
| 78-piece Pine, Vulkan | 5,356 → 2,882 ms (46.2%) | 1,469 → 609 ms (58.6%) | 253 → 190 ms (25.1%) |
| 6-piece Desert, Compatibility | 2,411 → 1,584 ms (34.3%) | 1,587 → 872 ms (45.0%) | 357 → 69 ms (80.8%) |
| 6-piece Desert, Vulkan | 3,720 → 2,913 ms (21.7%) | 1,665 → 892 ms (46.4%) | 415 → 81 ms (80.5%) |

Across the four cases, road placement took **51.3% less time**, object placement **63.3% less**, and opening the editor **39.8% less**. Each percentage compares the sum of the four before medians with the sum of the four after medians. The table gives the percentage decrease for each individual case. The road confirmation itself returned in 20–23 ms across the four medians. On Desert/Vulkan, opening spent a median 0.91 s in navigation and another 2.01 s waiting for the finished scene and its frame.

The Pine fixture begins with 78 road pieces and adds a tree. Dust Bowl Usability is a saved six-piece Desert circuit with curves, paint and four existing objects. It adds a rock. Each run also paints a line, undoes it and redoes it before placing the object. Each table cell is the median of three fresh Godot processes for that renderer, fixture and version. The order alternates between the versions. The fixtures have equal weight in the combined figures. The tests used a 1280 × 720 game window on Windows with an Intel Core i7-11700K and an NVIDIA GeForce RTX 3090. Vulkan uses Godot’s Mobile renderer on this PC. Physical Android latency and sustained frame rate remain unmeasured. [All samples and frame comparisons](evidence/editor-placement-loading-2026-11-26/results.json)

On a fresh launch, the **Continue Editing** button for Dust Bowl Usability took 2.42 to 1.49 s (38.5% less) on Compatibility and 3.69 to 2.83 s (23.1% less) on Vulkan. The draft was on disk before the button was pressed. The native navigation test also timed **Create Track** for Winter after cancelling the first navigation. It took 2.94 to 2.82 s (4.0% less) on Compatibility and 3.20 to 3.13 s (2.4% less) on Vulkan. All measured navigation runs kept the loading screen over the editor until the world was ready. [Button timings and individual runs](evidence/editor-placement-loading-2026-11-26/browser.json)

## Changes

| ID | Workflow | Implementation |
|---|---|---|
| PL01 | Open a draft | The selected document starts compiling under the loading screen. Its road worker receives the compiled track while the main thread builds the controls. Terrain cells can be calculated before the renderer loads. The editor requests the active biome’s textures and prepares Desert ground cover with its original elevation. The actual camera and offscreen material samples draw together. Covered desktop uploads allow up to 49,152 vertices or 6 ms per frame. |
| PL02 | Confirm a road | A 175 ms pause coalesces rapid approvals. The canvas draws each accepted piece immediately. Native routines collect the nearby geometry and produce compact verge and sand-bank streams. The worker indexes identical road corners and skips the final GPU readback when it can prove the encoded vertices are distinct. |
| PL03 | Place an object | Compatible additions copy the preceding compiled road and stamp the new objects. Other edits use the full compiler. The editor validates and writes each accepted revision while it updates the scene. It keeps ground cover whose inputs still match, updates existing mask textures and uploads each static prop directly to its final draw group. |
| PL04 | Choose an object or bridge | Each biome’s first object has a prepared thumbnail from the same studio renderer. The two desktop renderers have their own images. The existing version key selects the matching asset. Bridge preview cards load when the picker opens. |

The core sources are under `game/core`, `game/editor`, `game/track`, `game/rendering` and `native/track_geometry`. The native build includes the content-addressed Windows library and both Android libraries. The file receipt lists each changed path and its checksums. A private checkout reproduced all 56 files byte for byte by applying the patch in both directions. [Code and asset patch](evidence/editor-placement-loading-2026-11-26/source.patch) [Changed files and qualified assets](evidence/editor-placement-loading-2026-11-26/verification.json)

## Verification

- Both desktop renderers passed 277 acceleration checks. On the 78-piece draft, the worker reduced the road upload from 721,980 to 305,076 vertices. The encoded surfaces and bounds matched the original. The full compiler and the accelerated object path produced the same simulation fields. Tests also covered larger extents, generated scenery and ground-changing objects.
- All 18,432 terrain checks, 809 road tile checks, 109 incremental road checks, 48 verge checks and eight raster checks passed. The running editor passed 271 workflow checks and 22 rapid-road checks. Three approvals 100 ms apart stayed responsive and produced one detailed refresh. The geometry, transaction, native-fallback, road-packet and driving checks passed. All 638 production scripts parsed.
- Across 24 paired first-frame captures, the largest difference was 43 levels in one 8-bit color channel. Across five separate settled biome views per renderer, nine matched pixel for pixel. The Winter Vulkan view differed by one level in one pixel. In a separate Pine tree placement after Vulkan shader specialization settled, 51 pixels differed by at most 43/255 per channel. In two settled comparisons, 30 pixels exceeded five levels per channel. The 153 drawables matched in geometry, transforms, visibility and shadow settings. The tree, its contact shadow and the low ground cover also matched in material parameters. The observed pixel difference remains.
- All ten prepared toolbar thumbnails passed independent redraw checks. The Compatibility Desert thumbnail differed in four of 475,048 channels by one level. The other nine were byte-identical.
- The package checker verified 32 track identities and 198 installed race resources. Rebuilding the tracks matched every installed race scene and checkpoint layout on both renderers, with 267 checks per renderer. The standalone scene comparator reported the same 66 resources still in use at shutdown on both builds. Checking the mesh-packing flag when scheduling the editor worker removed one GDScript that an intermediate version retained. Both versions reported the allocator diagnostic and the same two Compatibility texture allocations. The editor workflow and timing runs exited cleanly.
- Windows x86-64 and both Android native libraries matched their symbol mappings. All four load segments in each Android ELF had 16 KiB alignment. Physical Android timing and device rendering remain untested.

## Reproduce

Run the comparison from the revised checkout with the pinned Godot 4.7.2 binary and two imported projects. Use a copy of the immediately preceding editor as the baseline, or reverse the linked source patch in a separate copy of the revised project. The benchmark creates disposable local profiles, checks both versions with the same driver, and prints the per-operation medians and percentage reductions.

```powershell
$engine = 'C:/apps/Godot 4.7.2/Godot_v4.7.2-stable_win64_console.exe'
python scripts/benchmark_editor_edits.py --godot $engine --baseline 'PATH/TO/BASELINE/game' --candidate game --result build/editor-placement.json --captures build/editor-placement-views
python scripts/benchmark_editor_edits.py --godot $engine --baseline 'PATH/TO/BASELINE/game' --candidate game --fixtures saved --draft-browser --result build/editor-draft-browser.json
& $engine --path game --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/test_editor_placement_acceleration.gd
& $engine --path game --audio-driver Dummy --rendering-method mobile --script res://tests/test_editor_placement_acceleration.gd
& $engine --path game --audio-driver Dummy --rendering-method mobile --script res://tests/bake_editor_default_thumbnails.gd -- --check
& $engine --path game --audio-driver Dummy --rendering-method mobile --script res://tests/test_editor_entry.gd -- --timings
python scripts/bake_race_worlds.py --godot $engine --project game --check
```

The thumbnail baker uses the five default objects and supports both desktop renderers. Omit `--check` to rebuild their native textures after an artwork revision.
