# Biome bridge architecture

[Before](evidence/biome-bridges-2026-11-23/models-before.png) · [New structures](evidence/biome-bridges-2026-11-23/models.png) · [Race camera](evidence/biome-bridges-2026-11-23/in-race.png) · [Editor selector](evidence/biome-bridges-2026-11-23/picker.png)

## Structures

| Biome | Architecture |
| --- | --- |
| Grass/Pine | Paired timber trusses sit in iron shoes. Sawn chords, bolted gussets and a timber deck edge carry the same cedar finish from the ramp through the span. |
| Desert | A sandstone arcade uses a wider central opening where the span accommodates it. Recessed joints, projecting keystones, stepped springers and a terracotta course break up the masonry. |
| Night City | Staggered forked pylons carry fans of cable stays with bronze anchor sleeves. Set-in marker strips trace the folded parapets in the dark. |
| Winter | Red A-frames have collar ties and alternating braces. Snow sits on the exposed flanges and caps the solid windbreak at the deck edge. |
| Storm | A continuous petrol-blue bowstring rib carries alternating hangers. Flanged deck edges, splice plates and exposed bearings give the wet steel a distinct profile. |

**BB01** replaces the base structure on all five biome designs. Each has its own approach, edge profile, underside finish and primary structure. The geometry fits the original road cuts and stops at elevated junction openings. Material variation is authored in the bridge shaders and uses the existing structural draw batches. Dust clipping follows the chosen bridge structure on each span, including mixed styles. [Structure builder](../game/track/biome_bridge_visual.gd) · [Profile construction](../game/track/bridge_truss_bay.gd) · [Asphalt and structural assembly](../game/track/creator_bridge_visual.gd) · [Timber, steel and snow shader](../game/track/bridge_structure.gdshader) · [Masonry shader](../game/track/desert_bridge.gdshader) ? [Dust profiles](../game/vehicle/dust_bridge_clip.gdshaderinc)

**BB02** applies the matching biome design to spans that have no saved style, so existing tracks pick up the artwork without rewriting their documents. The six editor choices are still portable between biomes. Basic is now stored when chosen explicitly. The picker uses an atlas rendered from the new meshes. [Editor selection](../game/core/features/editor.gd) · [Style resolution](../game/editor/road_piece_catalog.gd) · [Document schema](schemas/creator-track-v5.schema.json) · [Atlas baker](../art_sources/environment/bake_bridge_picker.gd)

**BB03** refreshes the installed race worlds and their source identity. The matched deck arrays include the driveable geometry, UVs and ramp joins. The approach tests independently check canonical cells and content identity. [Visual cache identity](../game/track/track_visual_identity.gd) · [Installed catalogue](../game/race/bundled_world_catalog.gd) · [World baker](../scripts/bake_race_worlds.py)

## Mesh cost

The same 48 m, 10 m wide crossing was rendered with the previous and current versions of each biome option. The counts include structural batches and their lane paint. Night City ends 88 triangles above its previous model after adding the marker inlay.

| Biome | Previous triangles | Current triangles |
| --- | ---: | ---: |
| Grass/Pine | 6,610 | 5,306 |
| Desert | 6,624 | 5,488 |
| Night City | 4,770 | 4,858 |
| Winter | 5,002 | 3,882 |
| Storm | 7,002 | 5,778 |

## Verification

| Check | Result |
| --- | --- |
| Style selection, short spans, underpass soffit and oblique elevated junctions | 175 passed |
| Matched original and current deck arrays over six styles, five biomes and six lengths/cut combinations | 180 byte-exact matches |
| Bridge approaches and contacts | 60 and 16 passed |
| Bridge dust, including mixed styles | 129 passed on each desktop renderer |
| Bridge tire-trail clipping | 8 passed in desktop Mobile/Vulkan |
| Running editor with placement, style changes, undo, redo and draft reload | 39 passed each in desktop Compatibility and Mobile/Vulkan |
| Production GDScript parsing | 629 scripts, zero failures |
| Installed ship set | 32 tracks, 130 resources |
| Installed versus freshly generated Underpass, Slippery and Over and under | 41 passed on each desktop renderer, with pixel-exact bridge and surroundings layers |

An oblique junction fixture caught a mirrored side transform. The final build aligns the exterior profile with the canonical rail-side basis. A separate height probe caught a low soffit at the opening in the four non-stone biome designs. Their soffits now taper through the ramp and clear a 1.76 m envelope at the tested opening. Desktop capture and bundle comparisons use the pinned Godot 4.7.2 build. The bundle and tire-trail fixtures reported retained objects and resources after the assertions passed. Physical Android appearance and frame timing remain unmeasured.

The [review directory](../build/biome-bridge-refinement/) contains the native fixtures and full logs. The source checkpoint is available locally at `refs/codex/biome-bridge-refinement-20261123`.

```powershell
$engine = 'C:/apps/Godot 4.7.2/Godot_v4.7.2-stable_win64_console.exe'
& $engine --headless --path game --audio-driver Dummy --script res://tests/test_bridge_styles.gd
& $engine --headless --path game --audio-driver Dummy --script res://tests/test_bridge_approaches.gd
& $engine --headless --path game --audio-driver Dummy --script res://tests/test_bridge_contacts.gd
& $engine --headless --path game --audio-driver Dummy --script res://tests/test_editor_shipping_parse.gd
& $engine --headless --path game --audio-driver Dummy --script res://../build/biome-bridge-refinement/geometry.gd
& $engine --path game --rendering-method gl_compatibility --audio-driver Dummy --script res://tests/test_bridge_dust.gd
& $engine --path game --rendering-method mobile --audio-driver Dummy --script res://tests/test_bridge_dust.gd
& $engine --path game --rendering-method mobile --audio-driver Dummy --script res://tests/test_bridge_trails.gd -- "--folder=$pwd/build/biome-bridge-refinement/trails-final-captures"
& $engine --path game --rendering-method mobile --audio-driver Dummy --script res://../build/biome-bridge-refinement/editor.gd -- --compact "--review-out=$pwd/build/biome-bridge-refinement/editor-delivery-mobile"
& $engine --path game --rendering-method mobile --audio-driver Dummy --script res://../build/biome-bridge-refinement/race.gd -- "--output-dir=$pwd/build/biome-bridge-refinement/race-final"
& $engine --path game --rendering-method gl_compatibility --audio-driver Dummy --script res://../art_sources/environment/bake_bridge_picker.gd -- "$pwd/build/biome-bridge-refinement/bridge_styles-final.png"
python scripts/bake_race_worlds.py --godot $engine
python scripts/bake_race_worlds.py --godot $engine --check
& $engine --path game --rendering-method mobile --audio-driver Dummy --script res://../build/bridge-structure-review/bundle_diagnostic.gd -- underpass slippery "over and under"
```
