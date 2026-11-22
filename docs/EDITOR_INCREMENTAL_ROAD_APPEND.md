# Incremental road placement — 19 November 2026

| Requirement | Change |
|---|---|
| IA01 | Continue the running road-length sum when approving a new section. Resample the existing road if an earlier piece changed. |
| IA02 | Reuse unchanged section geometry and patch the editor raster around the additions and joins they affect. Copy the old raster at a whole-cell offset when an unpainted map grows. |
| IA03 | Show each accepted section over the existing scene immediately. Let successive placements share the detailed preview refresh while keeping the ordered recovery writer active. |

Placing a piece changed the key for the entire surface raster. The editor resampled existing sections and sent the whole grid through the road raster for each section, even when only one join changed. The mesh builder already had a separate dirty-tile path. The compiler now reuses section geometry when its piece and endpoint partners match. The changed sections define a conservative region, which is rebuilt in the same road and paint order using the existing raster routines. Road length carries the exact running sum, in the original segment order.

The editor starts the detailed refresh after a 650 ms pause in road approvals and between pointer gestures. Collision and driving readiness still follow the latest exact compile. The existing 2D road preview provides immediate placement feedback. Recovery writes use the ordinary ordered worker. Undo, Redo and saved documents keep the existing format and validation.

Explicit per-piece road materials, imported base maps, shrinking grids, growing painted grids and large dirty regions use the full raster. Those cases still reuse eligible section geometry and benefit from sharing the refresh. Later collision, scenery and terrain work still runs on the latest revision. There is no change to canonical track rules or formats. The full-compile comparison includes raw surfaces, paint exclusion, endpoint topology and every canonical `NativeTrack` field.

Implementation files are `game/editor/authoring_admission.gd`, `editor_canvas.gd`, `editor_state.gd`, `road_append_raster.gd`, `track_compiler.gd`, `prepared_track_cache.gd` and `game/core/features/editor.gd`. The regression is `game/tests/test_incremental_road_append.gd`. Two existing workflow wait helpers now account for a queued preview as well as an active worker.

The native test uses disposable local storage with online services disabled. Physical Android testing remains pending.

## Verification

| Test | Result |
|---|---|
| Incremental versus full compile | 109 checks passed. Covers overlapping roads, grid growth, paint protection and replay, fallbacks, and the road-length limit after an earlier edit. |
| Running editor on desktop Compatibility | 23 checks passed at 1280 x 720. |
| Running editor on desktop Mobile | 23 checks passed at 1280 x 720. |
| Existing editor workflow | 253 checks passed, including two Test Drive entries. |
| Production script parse | 608 scripts passed. |

The running editor accepts three consecutive pieces on a 78-piece track, draws them while keeping the old scene, writes all three to the recovery file, and starts one detailed refresh. Undo and Redo still operate one piece at a time. The final local raster covers 2,163 of 238,128 cells. The measured approval calls took 32.1, 22.5, 23.0 ms on Compatibility and 23.3, 21.7, 22.3 ms on desktop Mobile. Those measurements cover the scripted input and synchronous approval path. The detailed scene became current 4.42 and 4.61 seconds after the pending capture respectively, including the quiet period and the remaining scene work. Test stays disabled until it has the current compiled track.

| Pieces after addition | Geometries rebuilt | Sections rastered in patch | Raster cells updated | Full compile median | Incremental compile median |
|---|---|---|---|---|---|
| 13 | 2 | 2 | 2,904 / 238,128 | 120.1 ms | 128.4 ms |
| 45 | 2 | 3 | 2,904 / 238,128 | 266.9 ms | 256.3 ms |
| 79 | 2 | 3 | 2,904 / 238,128 | 511.1 ms | 475.8 ms |

The medians use three paired desktop samples for each fixed-size grid. Whole-job timings include stages beyond the road raster, and the 13-piece case slowed in this sample. The 79-piece raster touches 1.2% of the grid. The one-sample overlap case also ran slower in total while matching the exact full result. None of these numbers estimates Android frame time.

The three newly approved pieces extend the upper long lane in each capture. Its interim road fill appears before the final kerbs and shoulders. The saved state and Test availability are visible in the header.

- Compatibility [during refresh](evidence/editor-road-append/gl_compatibility/pending-three-roads.png) and [ready](evidence/editor-road-append/gl_compatibility/ready-three-roads.png).
- Desktop Mobile [during refresh](evidence/editor-road-append/mobile/pending-three-roads.png) and [ready](evidence/editor-road-append/mobile/ready-three-roads.png).

### Reproduction

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_incremental_road_append.gd
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_incremental_road_append.gd -Graphical -RenderingMethod gl_compatibility -TestArgument --app
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_incremental_road_append.gd -Graphical -RenderingMethod mobile -TestArgument --app
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_workflow.gd
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_shipping_parse.gd
```

[Raw logs](evidence/editor-road-append/validation) · [Measurement receipt](evidence/editor-road-append/report.json) · [Reversible source patch](evidence/editor-road-append/source.patch) · [Source checkpoint receipt](evidence/editor-road-append/source-checkpoint.json)
