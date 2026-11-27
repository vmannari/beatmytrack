# Super Rally windows and bodywork

The stock Super Rally now has six fitted windows with Volt’s glass shader. A narrow satin surround follows the coupe’s side opening, the central pillar meets the door shut line, and the windscreen reflects light over a continuous curved surface. The shoulder flows from the door into the rear quarter, with a shallow recess above the sill.

![Matched Garage views of the previous and revised Super Rally](evidence/super-rally-coachwork/garage-comparison.jpg)

[Full-size studio view](evidence/super-rally-coachwork/studio.png) · [Production race view](evidence/super-rally-coachwork/race.png)

## Changes

| ID | Model change | Verification |
|---|---|---|
| SRW01 | Curved windscreen and rear glass, paired door and quarter windows, black seals, bright side trim and a fitted header. The shared Volt shader supplies the reflections and seat silhouettes. | Six connected glass islands, six seal islands and two bright trim strips. Their 2,698 triangles have zero collapsed or reversed faces. The desktop checks cover opaque rendering and switching the Night City treatment on and off. |
| SRW02 | Reshaped the doors and quarters, refitted the front fender to the outer headlamp, and added fitted door pulls, parked wipers and bonnet extractor vanes. | On the existing 7,086-triangle painted skin, 312 vertices moved over 0.1 mm. The largest inward and outward movements were 32.94 mm and 11.23 mm respectively in the authored model before the vehicle’s 0.88 scale. Surface normal checks passed 16/16. |
| SRW03 | Rebuilt the native model, the prepared Garage and race assets, and the Super Rally presentation art. The shared dependency manifest also triggered a rebuild of the other five vehicles’ prepared assets. | The closest stock model increased from 22,800 to 26,352 triangles, a gain of 3,552 (15.6%). A second native bake reproduced the surface buffers, bounds and metadata of all 24 meshes. |

The offline authoring lives in `game/tests/support/challenger_coachwork.gd` and `game/tests/bake_challenger_hellcat.gd`. The native meshes and their two manifests live in `game/assets/vehicles/challenger_hellcat_v1/`. The production model uses `game/vehicle/super_rally_model.gd`, `game/race/electric_glass_lighting.gd` and `game/vehicle/prepared_asset_dependencies.json`. The shared glass checks live in `game/tests/test_challenger_hellcat.gd`.

## Verification

| Check | Result |
|---|---|
| Prepared Super Rally in the production Garage and race, including geometry and handling identity | 11/11 on Compatibility and 11/11 on desktop Vulkan |
| Model, glazing and night lighting | 33/33 on each desktop renderer |
| Super Rally modular assembly and fitted kits | 1,434/1,434 assembly and 316/316 fit |
| Full prepared bank | 1,188/1,188 checks across 273 resources |
| Driving regression and production script parsing | 72/72 driving checks and 625 scripts parsed |
| Picture imports and Garage catalogue | 67 imported textures matched their source digests, including all 49 Super Rally livery previews. All six catalogue entries passed their image and source checks. |

The initial Vulkan pixel comparison picked up temporal dithering in the workshop background. The test now freezes time and disables debanding in the test viewports during the exact opacity comparison. Physical Android appearance and performance remain unmeasured.

[Commands, results and geometry measurements](evidence/super-rally-coachwork/verification.json)

