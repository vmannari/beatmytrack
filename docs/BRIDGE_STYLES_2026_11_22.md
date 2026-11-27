# Selectable bridge structures

In the track editor, place or select a bridge and open **Bridge style** in the road toolbar. New placements start with the current biome’s design. Each span can use any design, including Basic. Existing documents omit the style field and open with their original low-profile rails and biome materials. Choosing Basic again removes the optional field.

[Six styles on the same track](evidence/bridge-structures-2026-11-22/styles.png) · [Editor picker](evidence/bridge-structures-2026-11-22/editor.png)

| Style | Structure |
| --- | --- |
| Basic | Low rail or sandstone coping, according to the track surface theme |
| Pine timber | Square timber trusses with raised horizontal beams |
| Desert sandstone | Open masonry arcade with individual wedge stones and projecting keystones |
| City cable-stayed | Slender towers with a fan of stays on either side |
| Winter A-frame | Red triangular trusses with horizontal ties |
| Storm steel arch | Blue-green bowstring arches with open diagonal bracing |

## Implementation

- **BS01, selection and storage.** The road-piece catalogue defines the six IDs. The editor displays thumbnails rendered from the game meshes, supports pending and placed pieces, and uses its existing undo, redo, draft and size-admission paths. The optional field is restricted to bridge pieces in the client validator and creator document schema. The compiler already carries individual piece properties into the race. [Editor](../game/core/features/editor.gd) · [New placements](../game/editor/editor_canvas.gd) · [Catalogue](../game/editor/road_piece_catalog.gd) · [Validation](../game/editor/road_pieces.gd) · [Schema](schemas/creator-track-v5.schema.json) · [Thumbnails](../game/assets/editor/bridge_styles.png) · [Translations](../game/localization/)
- **BS02, structure and clearance.** Each design fits the existing exterior rail band. At a junction, bays end at the opening. Clear runs shorter than four metres retain the base rail. Styles share the existing structural batch when their material matches. Mixing sandstone and metal on a track can add one mesh. [Bridge builder](../game/track/creator_bridge_visual.gd) · [Timber and metal profiles](../game/track/steel_bridge_visual.gd) · [Sandstone arches](../game/track/desert_bridge_visual.gd)
- **BS03, existing tracks.** All 32 shipped tracks retain their existing documents. The visual cache and installed scene catalogue were refreshed together with the concurrent grass-runoff work. [Visual identity](../game/track/track_visual_identity.gd) · [Shipped scenes](../game/race/baked_worlds/) · [Bundle catalogue](../game/race/bundled_world_catalog.gd) · [Build identity](../game/core/build_identity.gd)

## Verification

| Check | Result |
| --- | --- |
| Style contract, distinct shape, cross-biome material and mixed elevated junction | 132 checks passed |
| Comparison to the previous road and base structure | The road mesh arrays matched byte for byte in all 150 cases, covering five layouts, five biomes and six styles. All 25 Basic structures also matched the previous geometry. |
| Running editor at 1280×720 in Compatibility and 960×432 in desktop Mobile/Vulkan | 37 checks passed per renderer, including the visible structure after changing a placed bridge, undo, redo and draft reload |
| Bridge approaches, contacts and construction | 60, 16 and 114 checks passed. Five race laps finished without a contact. |
| Production script parsing | 625 scripts, zero failures |
| Shipped resource build and installation check | 32 tracks and 130 resources |

The style gallery uses the same camera, car position and Pine crossing for all six images. Desktop Vulkan also rendered all six designs on Desert. Physical Android appearance and performance have not been tested.

Installed and freshly generated scenes had identical geometry, material and checkpoint signatures for My way, Underpass, Slippery and Over and under on both renderers. All six isolated bridge-layer comparisons on the three tracks with full-scene differences were pixel-exact. The full-scene comparisons had one pixel-test failure in Compatibility and three in desktop Vulkan. My way also showed differences with the bridges hidden. The six-style race screenshot harness reported resources still in use during teardown after writing the images.

The validation used the pinned Godot console executable as `$engine`. The [regression](../game/tests/test_bridge_styles.gd), [local fixtures and logs](../build/bridge-structure-review/) and the commands below cover the reported checks.

```powershell
& $engine --headless --path game --audio-driver Dummy --script res://tests/test_bridge_styles.gd
& $engine --headless --path game --audio-driver Dummy --script res://tests/test_bridge_approaches.gd
& $engine --headless --path game --audio-driver Dummy --script res://tests/test_bridge_contacts.gd
& $engine --headless --path game --audio-driver Dummy --script res://tests/test_construction.gd
& $engine --headless --path game --audio-driver Dummy --script res://tests/test_editor_shipping_parse.gd
& $engine --headless --path game --audio-driver Dummy --script res://../build/bridge-structure-review/styles_geometry.gd
& $engine --path game --rendering-method mobile --audio-driver Dummy --script res://../build/bridge-structure-review/editor_styles.gd -- --compact "--review-out=$rootDir/picker-compact"
python scripts/bake_race_worlds.py --godot $engine
python scripts/bake_race_worlds.py --godot $engine --check
```
