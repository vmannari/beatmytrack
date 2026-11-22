# Super Rally triangle reduction and surface review

| Stock Super Rally | Before | After | Saved | Reduction |
| --- | ---: | ---: | ---: | ---: |
| Racing detail | 45,150 | 37,834 | 7,316 | 16.20% |
| Full detail | 80,892 | 67,726 | 13,166 | 16.28% |

These are visible master triangles on the assembled factory car, including its wheels. The Garage and race load the prepared assets. Each desktop renderer gave the same counts. [Matched whole-car views](evidence/super-rally-15/comparison.jpg) | [Projector close-up](evidence/super-rally-15/projectors.jpg)

## Geometry and shading

**SR15-01** sets a 15% reduction target for each stock tier. Four projectors now use 24 circumferential segments in racing detail and 32 in full detail, down from 48. Each machined band has a continuous circumferential normal and keeps the crease where the slope changes. On the right-hand projector pair, the maximum normal jump across facets fell from 2.825° to below 0.001° in both tiers.

**SR15-02** preserves the approved paint. The published native body and bonnet mesh files are byte-identical to the starting files in both tiers. This includes the front wings, door shoulders, rear shelf and scoop. A first candidate altered the bonnet highlight by up to 24.62° and missed five front-wing rays at full detail. Those paint changes were discarded. The final 9,494 paired bodywork samples have the same hit depths and shading normals to floating-point precision.

**SR15-03** reduces triangles in the grille backing, smoked rear optics, exhaust tips, door markings, glazing and stock wheels. The brake discs span their flat radial section once. The forged spokes use fewer longitudinal subdivisions and the full-detail rims retain their original circumference sampling. Across 1,221 windscreen rays per tier, the largest difference in surface depth was 0.515 mm in racing and 0.238 mm in full detail. The largest normal change was below 0.067°. All 160 trunk marking samples retained their paint backing.

**SR15-04** updates the native Super Rally bank, four modular stock bases, 78 prepared kit modules, Garage reference, 49 livery previews and the model's menu artwork. The other five cars' catalogue, header and selection PNGs match their starting checksums. A full preflight detected 83 stale Super Rally source receipts after the livery pictures changed. A second bake refreshed those receipts and the catalogue provenance.

## Verification

| Godot 4.7.2 check | Result |
| --- | --- |
| Complete prepared asset preflight | 551 resources, 2,267 checks passed |
| Super Rally modular geometry and kit fitting | 1,436 module checks, 316 kit checks and 144 fitted bonnet probes passed |
| Native markings | 172 contour checks and eight trunk seam checks passed |
| Stock presentation and budgets across the roster | 270 checks passed |
| Garage and race on desktop Compatibility and Mobile | Eight checks passed per renderer |
| Opaque windows and cabin probes | 30 checks passed per desktop renderer |
| Source and artwork | 606 production scripts parsed, 69 native texture imports verified |

The 28 whole-car comparisons cover both tiers, both desktop renderers and seven camera or light setups. Each pair uses the same camera, lighting and framing. Physical Android rendering and frame time were not tested. The broader test-script parser reports an unrelated outdated road-method override in `game/tests/profile_editor_phases.gd`. A repeated Compatibility App run passed its eight assertions and emitted a resource warning during shutdown. A fresh verbose repeat completed cleanly. [Measured results and commands](evidence/super-rally-15/verification.json)

## Changed sources and reproduction

The Blender authoring changes are in `scripts/challenger_reference_form.py`, `scripts/challenger_detail_geometry.py`, `scripts/challenger_exterior_geometry.py` and `scripts/prepare_challenger.py`. Factory wheel sampling is in `game/vehicle/super_rally_model.gd`. The stock ceilings are in `game/tests/test_competition_models.gd`.

The retained source panel cache and component labels under `art_sources/challenger_hellcat_v1` supplied the Blender conversion. The production Godot baker is `game/tests/bake_challenger_hellcat.gd`. The native resource list, surface surveys, stock counts and individual engine commands are in the measurement file. The comparison captures, source measurements, rejected paint candidate and isolated source/native Git checkpoint are under `build/super-rally-15`.
