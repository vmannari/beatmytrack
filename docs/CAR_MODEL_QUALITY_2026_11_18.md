# Car model quality review

Reviewed all six stock cars in the full-detail and racing models, using matched front, rear, side, overhead and distant views. The Rally bonnet and Hovercraft canopy received targeted geometry repairs. [Before and after comparison](evidence/car-model-quality-2026-11-18/comparison.png)

## Changes

- **CMQ01 Rally bonnet.** The cream centre and blue shoulders now form one pressed surface with separate pigments and a continuous livery UV map. This removes the blue flecks in the reduced bonnet and brings back the row of cowl vents that the raised accent hid. Both native tiers use the joined panels. The adjoining stock paint and fitted-hood routing are exercised by the existing module suite. [Coachwork source](../game/vehicle/compact_coachwork.gd)
- **CMQ02 Hovercraft canopy.** Glazing, gaskets and sills now meet along common edges. The foot seats into the deck and the side rails follow the new join. The panel layout removes the covered geometry beneath the glazing and keeps the shape and position of the crown. The original surface packets for the rest of the mesh bank are byte-exact after its cache signature update. [Hull source](../game/vehicle/hovercraft_sport_hull.gd)
- **CMQ03 Prepared assets.** Rebuilt the affected native meshes, modular bases and kits, Garage assemblies and Compact header template. The shared dependency rule also required rebuilding Challenger's prepared consumers. The Challenger kept its original triangle counts. Refreshed the catalogue images, Rally and Hovercraft header thumbnails, and selection portraits.

## Stock model triangle counts

| Model | Racing before | Racing after | Full before | Full after |
| --- | ---: | ---: | ---: | ---: |
| Rally | 13,114 | 13,100 | 100,356 | 97,668 |
| Kart | 16,322 | 16,322 | 72,544 | 72,544 |
| Forklift | 17,445 | 17,445 | 148,048 | 148,048 |
| Volt | 19,037 | 19,037 | 114,644 | 114,644 |
| Hovercraft | 14,145 | 13,417 | 71,932 | 68,812 |
| Challenger | 45,150 | 45,150 | 80,892 | 80,892 |
| **Total** | **125,213** | **124,471** | **588,416** | **582,608** |

Counts sum the visible stock mesh masters before distance LOD, with shadow-only meshes excluded. Across the six cars the racing total fell by 742 triangles and the full-detail total by 5,808. [Native counts and comparison results](evidence/car-model-quality-2026-11-18/triangle-counts.json)

## Verification

- The baked boundary test passed 60 checks. The Rally joins have exact matching positions, normals and livery UVs. The Hovercraft joins have exact matching positions and a maximum normal difference of 0.521°. [Boundary test](../game/tests/test_car_panel_joins.gd)
- Source-to-prepared module checks passed 1,441 Rally and 1,288 Hovercraft assertions. Hovercraft kit checks passed 556, driving passed 72 and production parsing passed 598. The actual Garage and race routes passed 16 checks each in desktop Compatibility and Mobile.
- Kart, Forklift and Volt produced 30 byte-exact matched control PNGs. Challenger's separate-session controls show one to eight changed pixels per image across ten views. The two repaired cars were rendered through prepared bases on both desktop renderers and both quality tiers. The 24 retained native captures include the matched Compatibility comparisons and final Mobile views.
- All 551 prepared resources passed 2,267 checks in an isolated snapshot pinned to the inputs used for the bake. The live preflight caught four concurrent race/effect source edits that invalidate the shared prepared-asset source manifests. Those edits are preserved, and the live Garage and race route tests passed with the current sources. The shared live cache still needs regeneration for that separate change. The first concurrent Mobile capture also hit shader-cache creation errors. Repeats with independent test profiles were clean.
- Six catalogue images, six selection portraits and 11 image imports passed their checks. Physical Android testing was not performed. [Commands, results and retained checks](evidence/car-model-quality-2026-11-18/verification.json)
