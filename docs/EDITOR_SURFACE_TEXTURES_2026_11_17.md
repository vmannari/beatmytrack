# Actual terrain previews in the surface palette — 2026-11-17

Surface cards now show the actual in-game materials for the active biome. The owner requested actual textures after rejecting the illustrated surface icons. The preceding centred card layout, native captions and selection styling remain.

The plan below was written before implementation. ST01–ST03 are implemented and pass the stated desktop checks. Physical Android, owner appearance and real-player acceptance remain outstanding.

| ID | Change | Acceptance and status |
|---|---|---|
| ST01 | Build small patches through the production terrain builder, using its textures, shaders, biome colours and editor lighting. Puddle uses the production placed-hazard builder. | Pass: shared grass/snow/dune/city/factor texture bindings verified in all five biomes; Puddle uses the actual water hazard shader. No parallel terrain shader or replacement artwork. |
| ST02 | Bake previews and reuse bounded cached textures. | Pass: only one capture at a time, temporary viewport released, at most 20 entries and 4 MiB estimated CPU+GPU bytes. Rebuilding tools reuses the same ImageTexture. |
| ST03 | Preserve the centred cards, readable captions, selection and editing behaviour. | Pass: full App views at 960×540 and 1280×720 on both desktop renderers; inherited card/bounds checks, surface regression and production parser pass. Track-format and terrain-rendering sources are unchanged by this task. |

## Result and implementation

Previously the cards drew invented grain, grass blades and water ripples. Now each contains a 44×26 preview of the real material, above its existing centred caption. Choosing a biome changes the preview artwork and lighting. Painting and surface selection take the same actions as before; there is no additional menu.

`game/editor/surface_thumbnail.gd` builds a small NativeTrack through `NativeTrackVisual._build_terrain`. Puddle additionally uses `_build_placed_objects` and the real support-height path. This keeps the existing procedural water and puddle rendering, rather than substituting a flat PNG. It copies the editor environment, sunlight and camera height. Winter and desert surface variants intentionally share artwork where the production shader does; this change does not invent visual distinctions absent from the game.

The preview renders at 160×96, generates mipmaps and releases its SubViewport after three redraws. A shared LRU cache keys the biome, surface, editor lighting mode and native visual version. Only one capture can run at a time; no preview viewport stays rendering after the image is baked. The cache limits are 20 entries and 4 MiB estimated image+GPU storage, not a claim about total engine or driver memory. Initial capture latency and device performance still need Android review.

`game/editor/editor_button.gd` supplies the common frame and attaches the material preview. `game/core/features/editor.gd` supplies the current biome, editor world and numeric surface ID. This task's controller changes comprise only those assignments. A concurrent service/state refactor in that file is retained and excluded from the reversible task patch using a reconstructed current-services baseline; the original task-start snapshot is also retained.

## Validation

| Check | Result |
|---|---|
| Native full App, desktop Compatibility/OpenGL | 841 checks, 0 failures; 10 views |
| Native full App, desktop Mobile/Vulkan | 841 checks, 0 failures; 10 views |
| Surface modes regression | 53 checks, 0 failures |
| Production script parser | 598 scripts, 0 failures |
| Source fence across final validation | Four implementation/fixture inputs unchanged |

Each native run covers all five biomes at both sizes, actual texture bindings, the production puddle shader, temporary viewport release, cache bounds and texture identity after changing painting mode. Each made 20 captures and 100 cache hits. Final estimated cache storage was 3,281,600 bytes on Compatibility and 2,462,480 bytes on desktop Mobile. Both stay below the unchanged 4 MiB limit; the estimate uses each renderer's returned image data.

These are automated checks and visual inspection, not observed player behaviour or a physical Android test. The focused fixture does not repeat every editor workflow covered by the preceding [menu review](EDITOR_FINISH_2026_11_17.md). Surface behaviour is also covered by the existing 53-check regression. No actual terrain assets, shaders, road geometry or track persistence were authored by this task.

The initial fixture incorrectly supplied a `biome` field; TrackDocument stores `theme`. It was corrected to use the valid document schema and now asserts document validity and the displayed world theme before capture. That failure is retained in `validation/initial-fixture-theme.log`. During concurrent backend refactoring, a fresh App start also encountered an unresolved `backend/run_outbox.gd` preload; the pinned Import refreshed the script class cache and final App runs passed. No backend workaround or test threshold was introduced. Only disposable task-test processes/storage were used.

Commands, through the pinned 4.7.2 wrapper:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action Import -CommandTimeoutSeconds 300
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_surface_textures_2026_11_17.gd -Graphical -RenderingMethod gl_compatibility -CommandTimeoutSeconds 300
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_surface_textures_2026_11_17.gd -Graphical -RenderingMethod mobile -CommandTimeoutSeconds 300
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_surface_modes.gd -CommandTimeoutSeconds 300
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_editor_shipping_parse.gd -CommandTimeoutSeconds 300
```

Logs and measured reports are in [evidence/editor-surface-textures-2026-11-17](evidence/editor-surface-textures-2026-11-17). The source checkpoint records exact forward/reverse patch verification and preservation of the shared index during checkpoint creation. Standard retention applies; no task pin, owner-save/process, live-service, export or deployment action.

## Visual review

The preceding same-layout surface view is retained in the earlier evidence. Final views cover every biome and both sizes on each desktop renderer. Texture previews, caption visibility, centred alignment and selection outlines were reviewed visually.

| View | Before | After |
|---|---|---|
| Pine, Compatibility, 1280×720 | [Illustrated swatches](evidence/editor-finish-2026-11-17/gl_compatibility/02-surfaces-1280.png) | [Actual materials](evidence/editor-surface-textures-2026-11-17/gl_compatibility/surfaces-pine-1280.png) |
| Pine, desktop Mobile, 1280×720 | [Illustrated swatches](evidence/editor-finish-2026-11-17/mobile/02-surfaces-1280.png) | [Actual materials](evidence/editor-surface-textures-2026-11-17/mobile/surfaces-pine-1280.png) |
| Desert, desktop Mobile | — | [Actual materials](evidence/editor-surface-textures-2026-11-17/mobile/surfaces-desert-1280.png) |
| Winter, desktop Mobile | — | [Actual materials](evidence/editor-surface-textures-2026-11-17/mobile/surfaces-winter-1280.png) |

Remaining acceptance: owner appearance review and physical Android readability, first-open capture responsiveness and memory behaviour. No claim of Android validation, player timing or AAA acceptance is made.
