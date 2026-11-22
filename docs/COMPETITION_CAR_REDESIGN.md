# Six new vehicle models

**Current roster.** The owner kept the redesigned Hovercraft and requested the previous Rally, Super Rally, Volt, Kart and Forklift. The following six-car gallery records the earlier design review. [Current lineup and restoration](HOVER_RETAINED.md)

All six playable vehicles have original replacement exteriors. The existing wheelbases and steering axes set the packaging dimensions. The body sections, wheels, lights and chassis were authored around those dimensions in two detail tiers. The playable Garage and race both use the reduced tier. [Full-detail lineup](evidence/competition-car-redesign/lineup.jpg) · [Previous and current racing models](evidence/competition-car-redesign/comparison.jpg)

## The designs

| Vehicle | Design and construction |
| --- | --- |
| Rally | A three-door competition hatch with rolled wheel arches, four inset lamps, bonnet pins, a roof intake and a roof-mounted wing. Its cabin carries bucket seats, shoulder harnesses and a braced roll cage. |
| Super Rally | A long-bonnet, short-deck muscle coupe. A raised intake sits between two extractor banks. A broad lamp mask, rear light loops and a separate deck spoiler carry the horizontal shape across both ends. |
| Volt | A lower electric fastback with a curved roof, inset side stampings, a slim light signature, a closed nose and an integrated rear lip. Its cabin has a digital instrument panel and integrated seat restraints. |
| Kart | A bent-tube chassis with bearing supports, an exposed rear axle and powertrain, a removable nose and separate side pods. The established animated driver, seat and steering assembly fit the new frame. |
| Forklift | A counterbalanced industrial racer with an open overhead guard, a tracked lift carriage and forks, hydraulic hardware and a shaped rear counterweight. The smaller rear axle steers. |
| Hovercraft | A shaped pressure skirt supports a low deck and framed single-seat canopy. Two open ducts carry counter-rotating impellers and independently articulated rudders. |

[Rear, side and overhead studies](evidence/competition-car-redesign/turnaround.jpg) · [Actual Garage and race captures](evidence/competition-car-redesign/ingame.jpg)

## Implementation

- **CR01 — Stock geometry.** The offline authors build the surfaces directly from section curves, revolved profiles and mechanical dimensions. They emit indexed vertices, normals and UVs. The native library contains 322 scenes and 17 resources, totalling 13,149,041 compressed bytes on disk. The 3D exteriors use no donor mesh. The markings and equipment plates use the project's Barlow Condensed font. [Offline authors](../art_sources/competition) · [Native model library](../game/assets/vehicles/competition_v1)
- **CR02 — Materials and articulation.** Each car owns its paint and brake materials. Rolling and steering use the existing physics pivots. The four enclosed cockpits use six views baked from original seat, wheel and dashboard geometry. The glass projects those views according to camera position and combines them with the environment reflection. This keeps the cabin visible with one opaque glass pass. The cockpit is designed for an exterior camera. [Model assembly](../game/vehicle/competition_models.gd) · [Cockpit source](../art_sources/competition/cockpit.py) · [Glazing](../game/vehicle/electric_glass.gdshader)
- **CR03 — Customisation.** The three road cars have refitted bonnets, aero parts and body kits for their new body sections. The specialised vehicles and optional wheel designs retain compatible catalogue fittings. Paint, stickers and option IDs continue to work with saved appearances. A missing prepared module now completes the entire direct assembly from source. [Archived fitted road parts checkpoint](evidence/competition-car-redesign/checkpoint.json) · [Car integration](../game/vehicle/car_visual.gd) · [Livery placement](../game/vehicle/livery_catalog.gd)
- **CR04 — Game assets.** The modular bases, all 520 kit modules across the two tiers, six Garage assemblies, Rally header template, six catalogue pictures, six header icons and six selection portraits were rebuilt from the current sources. The prepared asset manifest covers the new native source library. [Dependency manifest](../game/vehicle/prepared_asset_dependencies.json)

## Geometry cost

These counts include visible stock triangles at the closest level of detail. They exclude shadow-only meshes. Both versions were measured through the native showroom. Each new racing model has prepared distance levels. The circuit camera, the number of competitors and the device determine the workload in a race.

| Vehicle | Previous racing | New racing | Previous full | New full |
| --- | ---: | ---: | ---: | ---: |
| Rally | 13,100 | 38,494 | 97,668 | 84,260 |
| Super Rally | 45,150 | 39,646 | 80,892 | 85,056 |
| Volt | 19,037 | 36,894 | 114,644 | 80,532 |
| Kart | 16,322 | 33,292 | 72,544 | 49,988 |
| Forklift | 17,445 | 33,544 | 148,048 | 46,616 |
| Hovercraft | 13,417 | 19,934 | 68,812 | 46,976 |
| **All six** | **124,471** | **201,804** | **582,608** | **393,428** |

The racing total increased 62.1%. The full-detail total decreased 32.5%. The four projected cockpits add texture storage and a glass texture lookup. Device frame time and memory remain unmeasured.

## Verification

| Check | Result |
| --- | --- |
| All fitted modules against direct assembly | 8,917 checks passed across six vehicles and two tiers |
| Prepared assets, metadata, dependencies and articulation | 551 resources, 2,267 checks passed |
| Stock identity, saved paint, lights, steering, fans, rudders, cabin textures and distance levels | 194 checks passed |
| Garage kit transitions, desktop Compatibility | 2,320 checks passed |
| Actual Garage and race, including Kart driver animation and canonical handling | 56 checks passed on desktop Compatibility and 56 on desktop Mobile |
| Driving and production parsing | 72 driving checks passed and 600 scripts parsed |
| Pictures | Six native catalogue images, six current portraits and 18 PNG imports verified |

Godot 4.7.2 ran both desktop renderers on a GeForce RTX 3090. All 18 showroom vehicle/tier/renderer combinations loaded their prepared bases. The kit transition run emitted six existing raw-PNG loading warnings for selection portraits. Both export presets explicitly include those source PNGs. The actual Garage and race runs completed without warnings. Physical Android testing and owner art acceptance remain outstanding. [Commands, input hashes, costs and raw results](evidence/competition-car-redesign/verification.json)

The first close-up review exposed wheelhouse light leaks, hard lower bumper corners and an unfinished stern. The replacements have backed wheelhouses, revised bumper returns and a closed stern. An initial rollback check caught an extra prepared-module attempt during direct recovery. The corrected implementation passes the original assertion. The first transition capture run used a resource path where the fixture required an absolute OS path. The repeated run saved the captures and passed the original thresholds. An intermediate editor import observed a concurrent build identity change. The final portraits and all image imports passed against the current identity.

## Rebuilding and inspecting the vehicles

To reproduce the six-car review, use the source revision recorded in the [redesign checkpoint](evidence/competition-car-redesign/checkpoint.json). The current authoring entry point builds the retained Hovercraft.

Run from the repository root with Python, NumPy, Pillow and the project's pinned Godot executable. These commands produce the geometry streams, cabin views and markings, then compile them to native Godot resources. After packing, refresh the client identity, bake the modular bases, kits, Garage assemblies and header template, then render the catalogue and header images. Refresh the identity again before baking the selection portraits. The final two commands check the prepared output.

```powershell
python art_sources/competition/build.py
python art_sources/competition/markings.py
python art_sources/competition/cockpit.py
& $godot --path game --headless --script res://../art_sources/competition/pack.gd
. ./scripts/build_identity.ps1
$reviewDirectory = 'build/competition-models'
Write-ClientBuildIdentity (Get-Location).Path $reviewDirectory
& $godot --path game --headless --script res://tests/bake_modular_car_bases.gd
& $godot --path game --headless --script res://tests/bake_modular_car_kits.gd
& $godot --path game --headless --script res://tests/bake_garage_cars.gd
& $godot --path game --headless --script res://tests/bake_header_simple_compact.gd
& $godot --path game --rendering-method gl_compatibility --script res://../scripts/bake_garage_previews.gd
& $godot --path game --rendering-method gl_compatibility --script res://tests/bake_header_car_thumbnails.gd -- --evidence-root=res://../build/competition-models
Write-ClientBuildIdentity (Get-Location).Path $reviewDirectory
& $godot --path game --rendering-method gl_compatibility --script res://tests/bake_garage_selection_portraits.gd
& $godot --path game --headless --script res://tests/test_competition_models.gd
& $godot --path game --headless --script res://tests/check_prepared_assets.gd
```

The retained capture scripts accept the original showroom settings and use private local records for the game routes. [Showroom capture](evidence/competition-car-redesign/showroom_capture.gd) · [Garage and race check](evidence/competition-car-redesign/garage_race_check.gd)
