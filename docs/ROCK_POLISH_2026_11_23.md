# Rock and cliff refinement

The cliff now has stepped beds on both sides, with fracture planes and a bank of fallen stone at its foot. The boulder has a weathered shoulder, the fieldstone sits low, the slate rises in inclined plates, and the pebble group contains seven separate stones. The editor overview uses reduced versions of the same sculpts.

[Cliffs and boulders, before and after](evidence/rock-polish-2026-11-23/cliffs-and-boulders.jpg) · [Fieldstone, slate and pebbles](evidence/rock-polish-2026-11-23/lower-stones.jpg) · [Placed in the editor](evidence/rock-polish-2026-11-23/editor.png) · [Woodland race view](evidence/rock-polish-2026-11-23/roadside.png)

## Surface repairs

The earlier meshes had open undersides. The boulders had a dark band that ran around each component at the same height, and the cliffs showed long triangular slivers at the ledges. Each new sculpt has a closed exterior. Smooth normals and a shared triplanar material carry the mineral detail across the face joins. Snow coverage uses the actual slope and height at each vertex. Winter cliffs and pebbles use the same exterior as the dry models, including from a low camera angle.

A race capture also showed a pale patch around the roadside boulder. Hiding the stone left the patch visible. Hiding the terrain revealed the cut in the road shoulder. The stone's rasterized collision mask was cutting through the verge and exposing the light kerb raster beneath it. The presentation mask now lets the verge continue underneath a placed or populated stone. In a 125 × 13 pixel strip at the boulder's foot, 69 pixels had all three colour channels above 177/255. The same strip had zero after the repair. Authored paint still takes priority and the car still collides with the stone. [Matched ground detail](evidence/rock-polish-2026-11-23/roadside-contact.jpg)

The 1K mineral texture combines luminance, ambient occlusion and two normal channels in one RGB image. Dario Barresi photographed the source and Rico Cilliers processed it. Poly Haven publishes it under CC0. [Rock Face 03](https://polyhaven.com/a/rock_face_03) · [Texture packing script](../art_sources/environment/pack_outcrop_texture.py)

| Prop | Full triangles | Editor overview triangles |
| --- | ---: | ---: |
| Fieldstone | 360 | 64 |
| Boulder | 650 | 94 |
| Pebbles | 560 | 140 |
| Slate | 520 | 106 |
| Cliff | 1,670 | 164 |

The five models total 3,760 triangles. The authored resource also contains the exposure values and overview models. It reproduced byte-for-byte in a separate bake. [Sculpt source](../art_sources/environment/sculpt_outcrops.py) · [Godot resource](../game/assets/scenery/outcrops.tres)

## Verification

Godot 4.7.2 rendered 45 matched views per desktop renderer, covering five models, three biomes and three angles. The focused test inspects the displayed triangle streams across all five biomes and the overview meshes. It checks paired edges, winding and degeneracy, winter colour continuity, and the road masks for placed, painted and populated stones. All five earlier models failed the paired-edge check. [Regression test](../game/tests/test_outcrop_surfaces.gd)

| Check | Result |
| --- | --- |
| Stone meshes, winter finish and shoulder masks | 120 checks passed |
| General prop geometry and integration | 954 checks passed |
| Surface paint preparation | 59 checks passed |
| Running editor, thumbnails, placement, undo and redo | 21 checks passed |
| Production script parser | 628 scripts passed |
| Rebuilt shipped tracks and independent installation check | 32 tracks and 130 resources passed |
| Fresh and installed stone views on The Wall and Dusty | 31 checks passed per desktop renderer. All four close views matched pixel-for-pixel. |

The two installed tracks also matched their fresh node, mesh, instance and material signatures. The full-scene image comparison differed at one pixel on The Wall in Compatibility and at six pixels on Dusty. On desktop Vulkan, The Wall matched and Dusty differed at 581 of 307,200 pixels. The comparison harness reported retained resources at shutdown.

The separate road-loading suite reported eight mesh-attribute comparisons across four biomes. The preceding-art control reproduced the same eight failures among 682 checks. Physical Android appearance and performance remain unmeasured.

```powershell
$engine = 'C:/apps/Godot 4.7.2/Godot_v4.7.2-stable_win64_console.exe'
python art_sources/environment/sculpt_outcrops.py
& $engine --headless --path game --script res://tests/test_outcrop_surfaces.gd
& $engine --headless --path game --script res://tests/test_prop_refinement.gd
& $engine --headless --path game --script res://tests/test_paint_preparation.gd
& $engine --headless --path game --script res://tests/test_editor_shipping_parse.gd
python scripts/bake_race_worlds.py --godot $engine
python scripts/bake_race_worlds.py --godot $engine --check
```
