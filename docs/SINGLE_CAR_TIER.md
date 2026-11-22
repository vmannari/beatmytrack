# Racing models for the Garage and race

All six playable cars use their racing meshes for the stock car, Garage customisation and fitted kits. Super Rally drops from 37,834 to **32,024 triangles**, a saving of **5,810 (15.36%)** from the preceding racing model. The figures below count the visible stock car at its closest distance, including the wheels. [Super Rally before and after](evidence/single-car-tier/super-rally.jpg)

| Factory car | Previous racing triangles | Current racing triangles |
| --- | ---: | ---: |
| Rally | 13,100 | 13,100 |
| Super Rally | 37,834 | 32,024 |
| Volt | 19,037 | 19,037 |
| Kart | 16,322 | 16,322 |
| Forklift | 17,445 | 17,445 |
| Hovercraft | 19,406 | 19,406 |

## Model removal

The Garage, wash, menu pictures and race share the racing assets. Callers that still request full detail resolve to the same stock and kit meshes. The stock and kit bakers publish one tier. The active modular bank contains 12 fixed or editable stock scenes and 260 fitted kit scenes across the playable roster.

The removal covers the 13 full-detail modular bases (including a legacy Pickup), 260 full-detail kits, nine separate Garage reference cars, and their distinct full-detail parts in the active native mesh banks. In total 2,026 files occupying 71,512,828 bytes were retired. This measures files in the working tree. The original modelling references, shared component meshes and historical review materials remain available for authoring.

## Super Rally surfaces

Most of the saving came from the painted body (4,006 triangles) and bonnet (808). The remaining 996 came from the dark trim, red details and body accents. The offline reduction selects existing vertices in mirrored pairs, checks the surrounding triangles for inversions and retains the original shading normals at surviving vertices. The bumper shelf and the upper front wing joins have additional protection.

| Paired surface measurements | Samples | 99th percentile depth change | Largest depth change |
| --- | ---: | ---: | ---: |
| Bonnet | 1,119 | 0.83 mm | 1.42 mm |
| Front wings | 1,192 | 1.61 mm | 3.69 mm |
| Door shoulder | 1,221 | 1.44 mm | 1.58 mm |
| Rear shelf | 1,213 | 0 mm | 0 mm |
| Windscreen | 1,221 | 0 mm | 0 mm |

Every ray that hit these surfaces before the change also hit afterwards. The largest sampled shading-normal change was 6.16 degrees on the front wings. The projector normal discontinuity remained below 0.001 degrees. Fitted bonnet parts sat within 0.93 mm of the racing skin against a 2 mm limit. The first reduction exceeded 13 mm on the rear shelf, which prompted the additional protection. [Surface measurements and verification](evidence/single-car-tier/verification.json)

## Verification and reproduction

- The complete modular assembly suite passed 8,965 checks. The roster presentation suite passed 270, exercising stock appearance, articulation, distance detail and legacy quality requests.
- The Garage and race passed 56 checks on each desktop renderer, Compatibility and Mobile. The Garage entry suite passed 122 checks, the wash surface suite passed 54 and Super Wash passed 299. Physical Android rendering and frame time remain unmeasured.
- The Kart retains its animated steering mesh, fixed suit and helmet. Its finish passed 67 checks and native steering passed 169. Historical steering probes now read the byte-identical combined driver from its existing offline comparison fixture.
- All 608 production scripts parsed. The wider scan of 2,406 scripts reported two failures outside the vehicle code. The editor profiling fixture overrides an older road method signature, and the daily event install fixture references a missing nested `DailyApp` type.
- The complete prepared-asset preflight passed 1,188 checks over 273 resources and the retired stock and kit paths. `python scripts/prepare_car_assets.py --verify` also runs the dependency and catalogue picture checks. All 69 menu, Garage and livery texture imports matched their source images.
- The Blender converter uses the measured source panels and component labels in `art_sources/challenger_hellcat_v1`. Run `scripts/prepare_challenger.py` in Blender with those two files and an output directory of `build/challenger-racing-source`. The bonnet and wing fitting guides exist in the Blender session. Only the racing GLB is exported.
- In the Godot project, `res://tests/bake_challenger_hellcat.gd` reads that directory and applies the recorded vertex remaps. A fresh Blender conversion and Godot bake reproduced the packed surface arrays, bounds and metadata of all 22 native meshes. The five remaps were also independently regenerated from the previous native racing arrays. The comparison captures, individual engine logs, original removed files and reversible source checkpoint are under `build/single-car-tier`.
