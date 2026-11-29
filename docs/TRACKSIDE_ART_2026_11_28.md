# Trackside art review, 28 November 2026

The visual review used the production object browser and the normal overhead race camera. The initial contact sheet covered 57 stock object previews. The work then concentrated on the fallen log, parked vehicles, liquid surfaces and eight pieces of circuit furniture. The existing object identifiers let saved tracks and thumbnails pick up the revisions.

| Area | Original and revised views |
| --- | --- |
| Roadside vehicles, log, oil and puddle | [Studio comparison](evidence/trackside-art-2026-11-28/verge-comparison.jpg) |
| Parked vehicles, oil on asphalt, puddle on asphalt and painted water on a grass verge | [Matched race camera](evidence/trackside-art-2026-11-28/roadside-race.jpg) |
| Paddock buildings, bale, boards and flag | [Studio comparison](evidence/trackside-art-2026-11-28/paddock-comparison.jpg) |
| An original shipped Storm puddle | [Thunder Freight in the rain](evidence/trackside-art-2026-11-28/storm-puddle.jpg) |
| The structures at driving distance | [Grass and Winter race views](evidence/trackside-art-2026-11-28/paddock-race.jpg) |

[Original object catalogue contact sheet](evidence/trackside-art-2026-11-28/catalogue.jpg)

## Repairs

| ID | Finding and change | Primary sources |
| --- | --- | --- |
| TA01 | The former log had a straight fluted silhouette and evenly spaced pegs. The new fallen birch tapers, bends and forks, with splintered end grain, transverse bark marks and a fitted Winter snow cap. | `fallen_birch.gd`, `birch_bark.gdshader`, `prop_nature.gd`, `winter_prop_finish.gd` |
| TA02 | Oblique sunlight produced diagonal bands across parked roofs. A shadow-disabled control isolated the shadow contribution. The revised roofs have a crown and a small shadow-receiver offset. Closed deck ends, recessed wheel wells, fitted panes and new wheels repair the bodywork. The van has a cargo panel, and both wrecks use dented coachwork. | `prop_structures.gd`, `prop_geometry.gd`, `trackside_coachwork.gdshader`, `native_track_visual.gd` |
| TA03 | Hard arcs and a blue patch followed the old puddle footprint. Oil and puddles now use one upward-facing sheet each. Oil has localized interference colours. The translucent puddle reveals the surface beneath it. Painted water has a shallow margin, subdued reflections and moving wind patches. A sparse record of the underlying surface separates its appearance from the grip grid. | `hazard_visual.gd`, `hazard.gdshader`, `liquid_film.gdshader`, `liquid_relief.gdshaderinc`, `terrain.gdshaderinc`, `track_compiler.gd`, `native_track.gd`, `terrain_uniform_regions.gd`, `road_surface_height.gd` |
| TA04 | The service garage and marshal booth had similar house silhouettes. The garage now has a clerestory and a recessed shutter. The booth has wraparound glazing and bundled flags. A canopy and alternating seat banks distinguish the grandstand. The straw bale has tied, compressed flakes and three damage states. | `circuit_buildings.gd`, `prop_structures.gd`, `pressed_hay.gd`, `breakable_prop_visual.gd`, `art_sources/environment/bake_pressed_straw.py`, `game/assets/textures/pressed_straw.png` |
| TA05 | The brake board read 001 from one approach. Both faces now read 100. The chevron retains its world-space direction, the banner carries diagonal race graphics, and the checkered flag has a folded silhouette visible from either side. | `circuit_graphics.gd`, `prop_equipment.gd`, `test_circuit_markings.gd` |

The five native Storm grids already contain their historical puddle grip stamps. The native-grid baker reads the original authoring layouts, recovers the asphalt or kerb in each covered cell, and stores a small table keyed by the hash of the original file. New and edited creator documents record this information while compiling. The baker and its generated table are `bake_native_puddle_substrates.gd` and `builtin_puddle_substrates.gd`.

The default prop previews, reduced editor models and all 75 affected biome/object memory estimates were refreshed. The estimates use the largest result from headless, desktop Compatibility and desktop Vulkan. The main integration points are `overview_prop_models.gd`, `creator_prop_costs.gd`, `surface_thumbnail.gd`, `surface_shader_variants.gd`, `bundled_world_geometry.gd` and `track_visual_identity.gd`.

## Geometry at racing distance

| Object | Triangles | Object | Triangles |
| --- | ---: | --- | ---: |
| Parked utility car | 2,344 | Panel van | 2,298 |
| Stripped wreck | 2,140 | Burning wreck | 2,656 |
| Fallen birch | 1,294 | Straw bale | 2,598 |
| Service garage | 1,521 | Marshal booth | 1,129 |
| Grandstand | 1,724 | Oil or puddle | 80 each |

## Verification

Godot 4.7.2 on Windows rendered all 15 objects on desktop Compatibility and desktop Vulkan. The roadside fixture places vehicles, birch, oil, puddle and painted water in the same shot. The paddock fixture uses Grass and Winter. The camera pose and lens match between original and revised race captures. Clouds and ripple phase can vary between launches.

| Check | Result |
| --- | --- |
| Prop geometry and appearance contracts | 954 passed |
| Breakage and damage models | 48 passed |
| Night props and effects | 104 passed |
| Covered hazard redraw and race reveal | 16 passed on Compatibility. An earlier run during parallel shader baking timed out on the 15-second race reveal and failed four checks. The isolated repeat passed. |
| Opposite-approach sign graphics | 3 passed |
| Driving and contact assertions from the hazard suite, through its last pre-editor check | 211 passed |
| Terrain mask and overlapping puddles on asphalt and painted water | 18,439 passed |
| Native Storm puddle underlays | All 320 cells across ten puddles on five tracks match the independently compiled dry surface, including 295 asphalt and 25 kerb cells. |
| Production script parsing | 644 scripts passed |
| Placing seven revised objects in a live editor, then undo and redo | 20 passed |
| Default thumbnails | Five biomes regenerated and checked per renderer. The first Vulkan repeat exceeded the existing colour threshold on Pine by one level. A fresh bake and repeat passed the original tolerance. |
| Installed and freshly built scenery on Ajorata and Thunder Freight | Both structural comparisons passed on both renderers. Compatibility passed all 31 checks. Vulkan passed 30 of 31 checks. |
| Shipped race scenes | Rebuilt all 32 tracks with the pinned engine. The independent install check accepted all 198 resources. |

The older editor surface-card suite recorded 46 failures out of 711 checks. All 46 reproduced with the prior art, covering existing editor dimensions, colours and grass-texture bindings. The older hazard integration suite stopped at its deleted-tree draft save. The same document was rejected by the prior art control. All puddle provenance assertions passed.

The Vulkan overview of Ajorata matched pixel for pixel. On Thunder Freight, 46 of 307,200 pixels differed in the first comparison and 889 in an isolated repeat. The geometry and material signatures matched. The larger repeat concentrated on the wet roadway. Matching areas around the two puddles differed by at most one colour level. The earlier artwork also exhibited small pixel differences in a separate visual control. That archived pack failed its historical source-identity check, so the control cannot establish an exact baseline. The bundled comparison tool also reported retained resources at shutdown. The four-view capture completed cleanly.

An intermediate pack was rejected by the bake integrity check. A fresh run installed all resources and passed the separate catalog and payload check. The precise cause of that intermediate rejection was not recorded.

The private source checkpoint includes the original texture, model and shader sources, editor previews, tests and gallery. The installed race pack in the working tree also incorporates the active editor road-piece source. Rebuilding the pack generates the appropriate catalog for another checkout.

## Reproduction

The commands below use PowerShell from the repository root. The capture script writes individual studio views and all four race views to the supplied directory.

```powershell
$engine = 'C:/apps/Godot 4.7.2/Godot_v4.7.2-stable_win64_console.exe'
foreach ($name in 'test_prop_refinement','test_breakable_props','test_night_props','test_circuit_markings','test_editor_shipping_parse') {
    & $engine --headless --path game --audio-driver Dummy --script "res://tests/$name.gd"
}
& $engine --headless --path game --audio-driver Dummy --script res://tests/bake_native_puddle_substrates.gd -- --check
& $engine --path game --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/test_terrain_uniform_regions.gd
$capture = (Resolve-Path 'docs/evidence/trackside-art-2026-11-28/capture.gd').Path
foreach ($method in 'gl_compatibility','mobile') {
    & $engine --path game --audio-driver Dummy --rendering-method $method --script $capture -- "$pwd/tmp/circuit-art/review-$method"
    & $engine --path game --audio-driver Dummy --rendering-method $method --script res://tests/bake_editor_default_thumbnails.gd -- --check
}
python scripts/bake_race_worlds.py --godot $engine
python scripts/bake_race_worlds.py --godot $engine --check
foreach ($method in 'gl_compatibility','mobile') {
    & $engine --path game --audio-driver Dummy --rendering-method $method --script res://tests/test_bundled_race_worlds.gd -- 'thunder freight' 'ajorata'
}
```

Physical Android appearance and frame time remain untested.
