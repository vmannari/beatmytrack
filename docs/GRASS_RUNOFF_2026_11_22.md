# Grass biome sand runoff

- **GR01** bakes one seamless 512×512 tile from seeded colour variation, smaller patches and fine grain with sparse stones. `BASE_RGB`, `COLOR_VARIATION` and `STONE_COUNT` tune the bake. [Offline generator](../scripts/bake-grass-runoff.py)
- **GR02** applies the tile at 36 metres per repeat in world space across painted sand and the adjacent Grass biome shoulders. `grass_runoff_tile_metres` controls scale. The existing terrain weights, broken grass edge, contact shading, meshes and driving surfaces stay in use. [Material](../game/track/surface_detail.gdshaderinc) · [Track bindings](../game/track/native_track_visual.gd)
- **GR03** compares Blind Spot and Knot at matching default-camera poses. The revised surface has a muted beige base, softer fine grain and more visible metre-scale variation. [Compatibility comparison](evidence/grass-runoff-2026-11-22/comparison-gl.png) · [Desktop Mobile comparison](evidence/grass-runoff-2026-11-22/comparison-mobile.png)

The new albedo replaces the previous sand colour lookup. The shoulder also drops two redundant grit lookups. Geometry and draw count are unaffected by the material change. Godot imports the tile with mipmaps and BC1 or ETC2 compression. Either format has 174,776 bytes of image data including mipmaps. The specialized Grass terrain shader declares eight texture samplers.

## Verification

The offline bake reproduced the checked-in PNG pixels exactly. The horizontal and vertical wrap comparisons were within the ordinary adjacent-pixel variation of the tile. The matched race captures at 1280×720 and 960×540 retained the same camera size, track hashes and surface-cell hashes.

| Check | Passed |
| --- | ---: |
| Hazard physics and presentation | 218 |
| Editor surface workflows, headless and both desktop renderers | 53 per run |
| Road material and transition domain checks | 117 |
| Surface shader pruning | 39 |
| Production script parsing | 625 |
| Installed Blind Spot and Knot on both desktop renderers | 25 per run |
| Shipped race bundle integrity | 32 tracks, 130 resources |

The installed Blind Spot and Knot scenes both matched freshly generated meshes, materials, checkpoints and pixels on Compatibility and desktop Mobile. The standalone comparison harness emitted its previously observed Godot teardown warnings on each renderer.

The first after-capture reused cached shoulder materials from the old revision. Advancing the visual cache version corrected the join. A concurrent bridge change was integrated into the subsequent shared visual revision and the race bundle was regenerated from those inputs. [Capture fixture, full-size images and logs](../build/grass-runoff/) · [Reversible source and artwork patch](../build/grass-runoff/checkpoint/grass-runoff.patch)

Godot was pinned to 4.7.2. The captures use private local profiles. Physical Android testing was not performed.

```powershell
python scripts/bake-grass-runoff.py
& $engine --headless --path game --import --audio-driver Dummy
& $engine --headless --path game --script res://tests/test_hazards.gd --audio-driver Dummy
& $engine --headless --path game --script res://tests/test_surface_modes.gd --audio-driver Dummy
& $engine --headless --path game --script res://tests/test_road_material_blends.gd --audio-driver Dummy -- "--output=$outDir/road-blends" --domain-only
& $engine --headless --path game --script res://tests/test_surface_shader_pruning.gd --audio-driver Dummy
& $engine --headless --path game --script res://tests/test_editor_shipping_parse.gd --audio-driver Dummy
& $engine --path game --rendering-method gl_compatibility --audio-driver Dummy --script "$outDir/capture.gd" -- $outDir final-gl
& $engine --path game --rendering-method mobile --rendering-driver vulkan --audio-driver Dummy --script "$outDir/capture.gd" -- $outDir final-mobile
python scripts/bake_race_worlds.py --godot $engine
python scripts/bake_race_worlds.py --godot $engine --check
& $engine --path game --rendering-method gl_compatibility --position 10000,10000 --script res://tests/test_bundled_race_worlds.gd --audio-driver Dummy -- 'blind spot' 'knot'
& $engine --path game --rendering-method mobile --position 10000,10000 --script res://tests/test_bundled_race_worlds.gd --audio-driver Dummy -- 'blind spot' 'knot'
```
