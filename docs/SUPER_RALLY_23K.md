# Super Rally at 23,096 triangles

The stock Super Rally went from **27,174 to 23,096 visible triangles**, saving **4,078 (15.01%)**. Both the editable Garage assembly and the fixed race assembly meet the 23,097-triangle ceiling at the closest viewing distance. [Matched front, raking-light and rear views](evidence/super-rally-23k/comparison.jpg)

| Geometry | Triangles saved |
| --- | ---: |
| Main body paint and bonnet | 1,452 |
| Four factory wheels | 736 |
| Dark body trim and lamp housings | 676 |
| Chrome, daylight guides and reflector meshes | 576 |
| Painted panel seams | 260 |
| Red lenses, red details and body accents | 218 |
| Grille mesh | 160 |

## Surface normals

Some adjoining triangles carried different shading normals at the same point on a panel. The offline bake now gives their split vertices a shared normal where the faces meet within 12 degrees. It pins sharp folds and nonmanifold junctions, limits each adjustment to 10 degrees, and realigns tangent frames at the edited vertices. The side pressed edges and bonnet returns keep their separate highlight directions.

| Surface | Positions corrected | Largest split before smoothing | After smoothing |
| --- | ---: | ---: | ---: |
| Painted body | 58 | 9.22° | <0.001° |
| Bonnet | 28 | 10.53° | <0.001° |
| Dark trim | 30 | 3.37° | <0.001° |

These measurements compare the authored and baked normals on the final topology. The largest individual adjustment was 6.58 degrees. An independent regression test samples both sides of the installed car. The previous model fails all ten smooth-join checks and passes all six crease checks. The revised model passes all sixteen. The wheel spokes also have continuous normals around their cross-sections on both sides.

## Shape and fit

All 5,966 previously occupied test rays still hit the car. Sampled front-wing, rear-shelf and windscreen depths matched the previous model. The largest measured depth changes were 1.66 mm on the door shoulder and 2.58 mm on the bonnet. All 72 bonnet fitting checks passed, with a maximum attachment error of 0.99 mm. All 80 tested trunk marking vertices still have paint underneath them.

The factory wheels retain all ten spoke branches and the original tyre silhouette. The lamp housings and surrounds use sixteen angular stations with smooth radial normals. The white projector lenses keep their original geometry. The grille has slightly larger open cells. The eleven changed native meshes have the same counts of degenerate faces and nonmanifold edges as their predecessors.

## In-game verification

The Garage and race loaded the 23,096-triangle model on desktop Compatibility and Mobile. All 1,434 Super Rally assembly checks, 316 fitted-kit checks and 1,188 prepared-asset checks passed. Seven matched lighting and camera setups per renderer include two raking-light views. Physical Android appearance and frame time were not measured.

## Reproduction

Run the existing Blender converter with the retained source panels and component labels, then export the native arrays with `bake_challenger_hellcat.gd --reduction-inputs=<file>`. The reduction script regenerates the installed recipe byte for byte. A fresh native bake reproduces the surface data of all 22 installed mesh entries. The ordinary stock, kit and preview bakers publish the racing tier. [Measurements and verification](evidence/super-rally-23k/verification.json)
