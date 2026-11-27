# Editor foliage, rock formations and bridges

The eleven nature props and six bridge choices use the existing editor catalogue and saved object IDs. The pine supplied the reference for silhouette, scale and colour. The review images below come from Godot's placed-object builder, the editor and a playable crossing.

| View | Earlier art | New art |
| --- | --- | --- |
| Nature catalogue, including the reference pine | [Earlier nature](evidence/environment-art-2026-11-23/nature-before.png) | [Nature gallery](evidence/environment-art-2026-11-23/nature.png) |
| All six structures on one span | [Earlier bridges](evidence/environment-art-2026-11-23/bridges-before.png) | [Bridge gallery](evidence/environment-art-2026-11-23/bridges.png) |
| Race camera | | [Six bridge details with the car for scale](evidence/environment-art-2026-11-23/bridge-details.png) · [Woodland verge on desktop Vulkan](evidence/environment-art-2026-11-23/roadside.png) |
| Editor | | [Nature picker](evidence/environment-art-2026-11-23/picker.png) · [Bridge picker](evidence/environment-art-2026-11-23/bridge-picker.png) |

## Artwork and integration

- **EA01 · Foliage.** Forked limbs carry an uneven broadleaf canopy. The woodland shrub has paired broad leaves, while the firefly bush has narrow blue-green leaves and pendant buds beneath the moving lights. Bent grass blades carry seed heads, and the wildflowers have branching heads and folded ivory or lilac petals. The log tapers through six irregular trunk sections with a stripped patch, broken branches and exposed end grain. [Nature assembly](../game/track/prop_nature.gd) · [Leaf geometry](../game/track/leaf_geometry.gd) · [Night shrub](../game/track/prop_night.gd)
- **EA02 · Geology.** The rock has a broken shoulder, the boulder has a tall split mass, and low slate exposes inclined plates. Paired recessed stations cut vertical joints through the cliff's continuous bedding. A seamless mineral texture carries mottling and quartz across faces, with mipmaps for distant views. The texture is original and reproducible offline. [Rock geometry](../game/track/outcrop_geometry.gd) · [Shader](../game/track/outcrop_surface.gdshader) · [Material](../game/track/outcrop_surface.tres) · [Texture](../game/assets/textures/outcrop_minerals.png) · [Texture baker](../art_sources/environment/bake_rock_surface.gd)
- **EA03 · Bridges.** Basic uses a folded rail, reflectors, approach abutments and longitudinal girders on the steel deck. Pine has sawn queen-post timber trusses and bolted joint plates. Desert uses a raised masonry arcade with projecting pier courses and a recessed frieze. City has raked pylons with sleeved cable anchors. Winter has snow-capped red A-frames with collar ties. Storm uses flanged bowstring ribs and vertical hangers. Members stop at elevated road openings. [Deck and steelwork](../game/track/steel_bridge_visual.gd) · [Truss bays](../game/track/bridge_truss_bay.gd) · [Steel and timber finishes](../game/track/bridge_structure.gdshader) · [Masonry](../game/track/desert_bridge_visual.gd) · [Stone finish](../game/track/desert_bridge.gdshader) · [Bridge assembly](../game/track/creator_bridge_visual.gd)
- **EA04 · Editor and race.** Rock surfaces have a dedicated material batch. Winter placements retain their snow coverage. The dense editor overview uses simplified leaves, outcrops and logs. The editor cost table, bridge thumbnails, visual cache identity and installed scenes were refreshed. [Placed objects](../game/track/native_track_visual.gd) · [Winter instances](../game/track/winter_scenery.gd) · [Editor batches](../game/editor/placed_object_batches.gd) · [Overview](../game/editor/overview_prop_models.gd) · [Costs](../game/editor/creator_prop_costs.gd) · [Bridge thumbnails](../game/assets/editor/bridge_styles.png) · [Visual identity](../game/track/track_visual_identity.gd) · [World baker](../scripts/bake_race_worlds.py) · [Installed catalogue](../game/race/bundled_world_catalog.gd)

## Geometry cost

The shared Pine-theme prop regression counts triangles submitted by the placed object. The firefly bush is also tested in its native Night City biome. The editor uses conservative memory estimates for admission, so dense layouts containing many broadleaf trees, bushes or cliffs consume more of the existing scenery allowance.

| Model | Earlier triangles | New triangles |
| --- | ---: | ---: |
| Broadleaf | 584 | 3,156 |
| Bush | 240 | 1,496 |
| Firefly bush | 4,032 | 2,072 |
| Grass clump | 45 | 362 |
| Wildflowers | 477 | 1,664 |
| Log | 500 | 860 |
| Pebbles | 210 | 1,104 |
| Rock | 85 | 184 |
| Boulder | 85 | 276 |
| Slate | 155 | 200 |
| Cliff | 292 | 1,402 |

## Verification

Final checks used the project's Godot 4.7.2 console executable. Both desktop renderers drew the new nature and bridge models. A real editor session placed three nature objects and exercised undo and redo. A second session changed every bridge style and reloaded the saved draft.

| Check | Result |
| --- | --- |
| Shared prop geometry, transformed meshes and collision-data isolation | 954 checks passed |
| Night props, including shrub bounds and firefly behaviour | 104 checks passed |
| Bridge style selection, geometry and junction clearance | 132 checks passed |
| Bridge approaches and contacts | 60 and 16 checks passed |
| Running editor, nature placement and bridge styles | 21 and 37 checks passed |
| Production scripts | 628 parsed, zero failures |
| Installed race bake and independent installation check | 32 tracks, 130 resources |
| Fresh versus installed Underpass and Slippery | Both tracks matched structural checks on both renderers. Compatibility passed all 25 checks. Two full-scene Vulkan comparisons differed by one colour level. Rendering the bridge and surroundings separately gave exact matches on both tracks, 29 checks passed. The comparison harness reported retained objects and resources at shutdown. |

Three broader suites have outstanding failures. The same failing assertions reproduced with the preceding artwork in a separate project using the current editor and simulation. Construction reported two selection/checkmark failures at a crossing, while its five-lap run completed without contact. The grass and road-height suite reported 19 failures. The scenery distance-detail suite reported 46 failures involving the Ice Compact reduction. Physical Android appearance and frame timing remain unmeasured.

The initial nature-placement fixture tapped inside an existing cliff's selection area. Moving that tap to open ground produced the passing editor run. Earlier bake attempts rejected intervening art revisions. The final installation check succeeded against the finished sources.

The checks included the commands below. The local review directory contains the native capture scripts, per-renderer images and complete logs. [Review files](../build/environment-art-23/)

```powershell
$engine = 'C:/apps/Godot 4.7.2/Godot_v4.7.2-stable_win64_console.exe'
& $engine --headless --path game --audio-driver Dummy --script res://tests/test_prop_refinement.gd
& $engine --headless --path game --audio-driver Dummy --script res://tests/test_night_props.gd
& $engine --headless --path game --audio-driver Dummy --script res://tests/test_bridge_styles.gd
& $engine --headless --path game --audio-driver Dummy --script res://tests/test_bridge_approaches.gd
& $engine --headless --path game --audio-driver Dummy --script res://tests/test_bridge_contacts.gd
& $engine --headless --path game --audio-driver Dummy --script res://tests/test_editor_shipping_parse.gd
& $engine --path game --rendering-method gl_compatibility --audio-driver Dummy --script res://../build/environment-art-23/editor.gd -- "--review-out=$pwd/build/environment-art-23/editor-final"
& $engine --path game --rendering-method mobile --audio-driver Dummy --script res://../build/bridge-structure-review/editor_styles.gd -- "--review-out=$pwd/build/environment-art-23/editor-styles"
python scripts/bake_race_worlds.py --godot $engine
python scripts/bake_race_worlds.py --godot $engine --check
```
