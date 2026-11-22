# Super Rally at 27,174 triangles

The stock Super Rally went from 32,024 to **27,174 visible triangles** at the closest distance. That saves **4,850 triangles (15.14%)** against a ceiling of 27,220. The fixed racing car and editable Garage assembly have the same count. [Matched front and rear views](evidence/super-rally-27k/comparison.jpg)

| Super Rally surface | Before | After | Saved |
| --- | ---: | ---: | ---: |
| Main painted body | 11,152 | 7,950 | 3,202 |
| Painted panel seams | 2,002 | 1,418 | 584 |
| Dark trim | 2,798 | 2,268 | 530 |
| Smoked red lens | 616 | 390 | 226 |
| Red details | 584 | 420 | 164 |
| Amber details | 238 | 164 | 74 |
| Body accents | 450 | 380 | 70 |

## Surface quality

The body reduction reuses existing vertices and their shading normals. It removes a vertex along an open edge only when it sits between its two neighbors and within 0.65 mm of their connecting line. Painted seams are reduced as pairs so both sides follow the original curve within 0.15 mm at the original stations. The 80 measured trunk marking vertices retain their paint backing.

The bonnet, windscreen, projector meshes and wheels retain their previous geometry. Across 5,966 paired bonnet, front wing, door shoulder, rear shelf and windscreen samples, all previous surface hits remained. The largest depth differences were 1.07 mm on the front wings and 1.05 mm on the door shoulder. The bonnet, rear shelf and windscreen gave identical hit depths. An earlier candidate changed rear shelf shading by up to 11.31 degrees. The final reduction preserves the shelf and its supporting edges.

All seven changed meshes retain their connected component count, boundary component count and Euler characteristic. The counts of nonmanifold edges and degenerate faces also match their starting values. In seven matching camera and lighting setups per desktop renderer, at most 0.141% of all frame pixels changed by more than 16 levels in any RGB channel. [Geometry measurements, image comparisons and test results](evidence/super-rally-27k/verification.json)

## Verification and reproduction

- Both desktop renderers loaded the 27,174-triangle prepared car and passed the Garage and race checks. The Super Rally passed 1,434 modular assembly checks, 316 fitted kit checks and 72 bonnet fitting checks. The largest bonnet attachment error was 0.921 mm.
- The complete prepared-asset suite passed 1,188 checks over 273 resources. The roster presentation suite passed 270 checks and all 608 production scripts parsed. The car's Garage, menu and livery pictures were refreshed. Android frame time and appearance were not measured.
- The Godot native baker accepts `--reduction-inputs=<file>` to export the original packed positions, normals and indices from the Blender conversion. `python scripts/reduce_challenger_racing.py <inputs> <recipe>` regenerates the checked-in remaps. A fresh export reproduced the recipe byte for byte, and the normal Godot bake reproduced all 22 installed native meshes.
- The ordinary stock and kit bakers publish both assemblies from the same racing tier. `python scripts/prepare_car_assets.py --verify` checks the prepared resources and catalogue images. Per-run commands, native views and the reversible model checkpoint are under `build/super-rally-27k`.
