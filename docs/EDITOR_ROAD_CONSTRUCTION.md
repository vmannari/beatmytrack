# Local road construction refresh

| ID | Change |
|---|---|
| RC01 | Derive dirty tiles for an append from the old and new road footprints, endpoint partner changes, and nearby sections whose exposed kerbs can change. |
| RC02 | Prepare the sections that can contribute to dirty tiles and the sections that can cut those triangles. Reuse the existing planner, clipping, tile meshes, and scene swap. |
| RC03 | Prepare road meshes while the editor builds the terrain layer. Share the exact ground support and cancel work when its staging node leaves the scene. |

The 81-piece desktop stress case showed that most of the detailed refresh happened after the incremental raster finished. On Compatibility the detailed road phase took 2.63 seconds. Terrain and features took another 0.55 seconds. The old dirty-tile path applied its filter after preparing or replaying the geometry of every source piece.

The new path keeps the placed road in the canvas immediately. The editor calculates which road sections can affect the edited area, prepares their existing visual components in document order, and keeps installed tiles outside that area. Geometry with a possible overlap remains in the clipping input even where its own triangles sit outside the edited tiles. Terrain and the road worker can run concurrently. The same worker still assembles the exact kerbs, asphalt, shoulders and markings.

The tighter tile bounds apply to append-only updates in Pine, Storm and Night City with supported modular pieces. Folded outlines use the conservative existing tile plan. Bridges, splines, Desert, Winter, and edits that change the authored ground layers retain their existing preparation paths. Test Drive, persistence and publishing use the existing canonical track data and validation. The established endpoint picker and confirm workflow continue to use the same inputs.

## Validation

| Actual editor run | Until the latest scene and recovery file were current | Road stage after terrain | Source pieces |
|---|---|---|---|
| Compatibility before | 4.25 s | 2.63 s | 81 / 81 |
| Compatibility after | 2.32 s | 0.67 s | 28 / 81 |
| Desktop Mobile after | 2.57 s | 0.83 s | 28 / 81 |

The app test confirms three pieces on a 78-piece draft, checks the immediate canvas updates, and measures from the final pending screenshot until the latest compiled scene and recovery file are ready. The paired Compatibility run took 45.4% less wall time. The recorded road phase includes GPU installation and, after the change, overlaps CPU work with terrain, so its values represent time spent waiting in that phase. Native confirmation calls took 22.4–25.4 ms in those runs. These isolated samples measure the desktop stress fixture.

| Exact geometry case | Source pieces | Edited tiles | Updated mesh sections / full build |
|---|---|---|---|
| Pine | 28 / 81 | 8 | 30 / 150 |
| Storm | 28 / 81 | 8 | 37 / 187 |
| Night City | 28 / 81 | 8 | 125 / 675 |

Each of these three 81-piece fixtures contains an appended straight, attached curve and a crossing. The complete mesh keys for the retained tiles plus the patch equal those for a fresh planning build. Both final desktop captures are byte-identical to their corresponding ready captures from the preceding road-placement pass at 1280 × 720.

- 18 focused mesh checks, 809 existing road-tile regression checks, and 109 compile and road-admission checks passed.
- 24 real editor checks passed on each desktop renderer, including immediate placement, scene and recovery state, Undo and Redo.
- 253 workflow checks passed, including two Test Drive entries. The first workflow run reported a rendering-instance shutdown leak after its passing assertions. A fresh verbose repeat and the task-start control exited cleanly. All 608 production scripts parsed.
- A first candidate used the older wider dirty bounds and prepared 51 of 81 pieces in the actual editor. Its logs remain with the final evidence. The complete legacy T01?T04 run reports the same three handle positions and early editor-world access with the task-start scripts. The unchanged geometry section passed all 809 checks when run directly.

The editor still runs remaining full-track compile and presentation stages after a burst. Cases outside the tighter road tile plan can take longer. The two desktop renderer tests use disposable local roots. Physical Android testing was not performed.

[Compatibility during placement](evidence/editor-road-construction/gl_compatibility/pending-three-roads.png) · [Compatibility ready](evidence/editor-road-construction/gl_compatibility/ready-three-roads.png) · [Desktop Mobile during placement](evidence/editor-road-construction/mobile/pending-three-roads.png) · [Desktop Mobile ready](evidence/editor-road-construction/mobile/ready-three-roads.png)

### Files and commands

Road tile planning lives in `game/editor/road_update.gd`. Mesh sources are selected in `game/track/creator_road_geometry.gd`, and the editor starts the owned preparation job in `game/track/native_track_visual.gd`. The worker and support changes are in `game/editor/road_preparation.gd` and `road_preparation_job.gd`. The regression uses `game/tests/test_incremental_road_append.gd`.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_incremental_road_append.gd -TestArgument --geometry-construction
powershell -NoProfile -ExecutionPolicy Bypass -File .tmp/editor-road-construction/validate.ps1
```

The validation runner invokes the same `TestScript` action for the app scenario on both renderers using `--app --profile-construction --check-construction`, and for `test_editor_t01_t04.gd`, `test_incremental_road_append.gd`, `test_editor_workflow.gd` and `test_editor_shipping_parse.gd`. The before timing control used the instrumentation with no construction optimizations enabled. The legacy geometry-only run invokes the original geometry function through `.tmp/editor-road-construction/road-tile-regression.gd` with the pinned engine. The complete legacy control ran in a private project containing the six task-start files.

[Raw desktop and headless logs](evidence/editor-road-construction) · [Measurement receipt](evidence/editor-road-construction/report.json) · [Reversible source patch](evidence/editor-road-construction/source.patch) · [Checkpoint receipt](evidence/editor-road-construction/source-checkpoint.json)
