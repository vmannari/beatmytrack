# Track editor response time

The benchmark measures the time from an editor action until the updated 3D world has drawn and the recovery file contains the edit. Its five actions are road confirmation, a line brush stroke, Undo, Redo and prop placement. Opening the draft is timed separately.

## Measurements

| Draft | Renderer | Five edits before | Five edits after | Time saved | Open and five edits, before → after |
|---|---|---:|---:|---:|---:|
| 78-piece Pine draft | Compatibility | 12.59 s | 3.37 s | 73.2% | 18.69 s → 8.66 s |
| 78-piece Pine draft | Desktop Vulkan | 16.44 s | 4.32 s | 73.7% | 24.81 s → 11.38 s |
| Saved Desert circuit | Compatibility | 5.73 s | 4.14 s | 27.8% | 9.48 s → 7.22 s |
| Saved Desert circuit | Desktop Vulkan | 6.85 s | 4.63 s | 32.4% | 12.05 s → 9.89 s |

| Action | Pine, Compatibility | Pine, Vulkan | Desert, Compatibility | Desert, Vulkan |
|---|---:|---:|---:|---:|
| Open the editor | 6.10 s → 5.01 s | 8.38 s → 7.08 s | 3.68 s → 3.04 s | 5.15 s → 4.64 s |
| Confirm a straight | 2.78 s → 1.50 s | 2.97 s → 1.72 s | 2.46 s → 1.87 s | 2.52 s → 1.93 s |
| Paint a line | 3.51 s → 0.74 s | 4.91 s → 1.31 s | 1.51 s → 0.74 s | 2.08 s → 1.26 s |
| Undo the paint | 2.65 s → 0.29 s | 3.71 s → 0.29 s | 0.25 s → 0.48 s | 0.27 s → 0.46 s |
| Redo the paint | 2.71 s → 0.30 s | 3.75 s → 0.38 s | 0.25 s → 0.49 s | 0.26 s → 0.48 s |
| Place a tree or rock | 0.83 s → 0.24 s | 0.91 s → 0.32 s | 1.26 s → 0.48 s | 1.51 s → 0.54 s |

One pass through each draft, using the sum of the two median editing times, took 18.32 s → 7.51 s on Compatibility and 23.29 s → 8.94 s on Vulkan. That saved 59.0% and 61.6% respectively.

Including editor opening, the dense session used 53.7% less time on Compatibility and 54.1% less on Vulkan. The shorter Desert circuit finished faster on both renderers but fell short of 50%. A previously visited Desert state could reuse the complete cached scene in the original implementation. Undo and Redo now take longer there even as the initial brush stroke and prop placement finish sooner.

The dense Pine draft starts with 78 road pieces on a fixed grid. The saved six-piece Desert circuit, Dust Bowl Usability, has four curves, a brush stroke and four placed objects. Both use the production editor, an offline account, disposable local saves and a 1280 × 720 viewport. The profile checks the displayed pieces, paint, objects and exact saved document after each edit.

Each renderer, fixture and version ran three times in fresh processes. The order alternated between versions. Rows show median elapsed time. For the combined rows, the five action times were added within each run before taking the median. The host was a Windows PC with a Core i7-11700K and GeForce RTX 3090 running Godot 4.7.2. Desktop Vulkan used Godot’s Mobile renderer. Physical Android timing and sustained frame rate remain unmeasured. [Individual timings, input-handler timings and first-frame comparisons](evidence/editor-edit-performance-2026-11-26/results.json)

## Where the time went

| ID | Change | Main sources |
|---|---|---|
| EP01 | Painting formerly prepared all 79 road sources again on the dense draft. The editor now keeps the installed road meshes when their geometry inputs match. It updates shader masks, cover and authored objects for the new draft. In Desert it compares the elevation field and its bounds before retaining deformed geometry. Already-prepared meshes share the editor’s six-millisecond work budget. The earlier traversal could wait a full frame per mesh. | `game/editor/road_preparation.gd`, `game/editor/editor_world.gd`, `game/track/native_track_visual.gd`, `game/track/desert_road_relief.gd` |
| EP02 | Road construction tests only nearby outlines for exposed edges. Straight sections skip empty inside-kerb searches. Tile preparation finds triangles that can clip the edited area and preserves their original order. Large Pine previews emit complete verge triangles directly. The initial editor build also prepares the road while constructing the terrain. | `game/editor/road_update.gd`, `game/track/creator_road_geometry.gd`, `road_edges.gd`, `road_kerbs.gd`, `visual_road_join.gd`, `grass_road_verge.gd` |
| EP03 | Terrain preparation shares the visible cell grid with the preview cache key. It applies sparse collision-footprint overrides, fills the two texture banks from packed bytes and binds the region flags before uploading the textures. | `game/editor/preview_ground.gd`, `game/track/native_track_visual.gd`, `game/track/terrain_uniform_regions.gd` |

The editor records which geometry reached the screen even if another edit arrives while scenery is finishing. The next edit can then restore the correct predecessor. Painting new asphalt that changes the Desert relief still rebuilds the world and moves the supported objects with it.

## Verification

- The native and portable road builders each passed 15 mixed-geometry checks across Pine, Desert, Night City, Winter and Storm. The references cover a straight, curve, hairpin, spline and bridge, the ordered road mesh arrays, both terrain textures, collision, kerbs and snow banks.
- All 17 edit transaction checks passed. These cover road-node and mesh identity through paint, terrain changes, bridge and snow features, edits arriving during publication, and the full Desert rebuild when painted asphalt changes elevation. All 18,432 terrain checks passed, including all 256 combinations of occupied texture channels.
- Eight raster golden checks, 109 incremental compiler checks, 18 full-versus-incremental mesh comparisons, 809 road tile checks, 31 kerb checks and 48 verge emission and cancellation checks passed. The headless running-editor road burst passed 22 checks. The final live workflow passed 271 checks, including two Test Drive entries. All 630 live production scripts parsed.
- The final live editor passed 29 checks on each desktop renderer. The timed runs also checked every displayed and saved draft. Across the 24 paired 1280 × 720 first-frame comparisons, 11 images matched pixel for pixel and 23 were within two levels per color channel. The largest count of pixels differing by more than five levels was 30. A separate Vulkan tree-placement comparison after shader specialization settled differed by one level in one pixel. The receipt includes original-versus-original controls.
- All 64 shipped race scenes matched the original installed node, mesh, material and instance data, and all checkpoint layouts matched. Each renderer checked 32 tracks. The race-packet test passed 20 checks and driving passed 72. The six native grid tracks also contain authored road pieces. The comparison now prepares their road packets the same way as the production baker. The old comparison reproduced its Ellipse mismatch against the original sources.
- The race source catalogue and export identity were refreshed after those comparisons. The official package check verified all 32 track identities and 130 installed resources. The scene-comparison process reported 66 resources still in use at shutdown after finishing its assertions. The original-source control reproduced the same resource count and allocator diagnostic. [Test results, shipped tracks and resource checksums](evidence/editor-edit-performance-2026-11-26/verification.json)

The legacy preparation suite still reports 15 section-cache counter failures and its Pine fallback case reports three. The immutable race-packet path bypasses the per-section cache those assertions inspect. The legacy placement fixture reports its three Desert relief mismatches and stops on early access to the editor world. Both fixtures produced the same failures with the original sources. The timings above use the running editor after its normal startup gate.

## Reproduction

Use the pinned engine and two imported project directories. To reconstruct the original from the revised source, reverse the linked patch in a separate checkout. Run the comparison script from the revised checkout. It supplies the same test driver to both projects, alternates their order and writes each sample as it finishes.

```powershell
$engine = 'C:/apps/Godot 4.7.2/Godot_v4.7.2-stable_win64_console.exe'
python scripts/benchmark_editor_edits.py --godot $engine --baseline 'PATH/TO/ORIGINAL/game' --candidate game --result build/editor-edit-timings.json --captures build/editor-edit-views
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/profile_editor_edit_cycle.gd -Graphical -RenderingMethod gl_compatibility
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_edit_geometry.gd -TestArgument --transactions
& $engine --headless --path game --script res://tests/test_editor_edit_geometry.gd
& $engine --headless --path game --script res://tests/test_editor_edit_geometry.gd -- --fallback
& $engine --headless --path game --script res://tests/test_terrain_uniform_regions.gd
python scripts/bake_race_worlds.py --godot $engine --check
```

The editor driver is `game/tests/profile_editor_edit_cycle.gd`. The five-biome geometry references in `game/tests/fixtures/editor_edit_geometry.json` come from the original code. The native and portable builders produced the same references. [Reversible source patch](evidence/editor-edit-performance-2026-11-26/source.patch) · [Checkpoint file hashes](evidence/editor-edit-performance-2026-11-26/checkpoint.json)

To repeat the shipped-track comparisons, run the repository's scene test once for each renderer. It compares the freshly built scene with the installed scene and also draws the pair. This performance review used its structural and checkpoint comparisons for all 32 tracks. The Vulkan check reused the digest of each immutable resource within a track.

```powershell
& $engine --path game --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/test_bundled_race_worlds.gd
& $engine --path game --audio-driver Dummy --rendering-method mobile --script res://tests/test_bundled_race_worlds.gd
```
