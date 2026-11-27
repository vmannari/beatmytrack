# Volt GT model review

The [studio view](volt-gt.png) uses the packed game model in Godot Forward+ with studio lighting. The [Garage view](garage.png) uses the production workshop. The [matched silver comparison](silver-comparison.jpg) shows the previous and revised shapes with identical paint settings, camera and crop.

| Requirement | Change | Measurement |
| --- | --- | --- |
| GT01. Hood and nose | Rounded the front corners, smoothed the hood crown and fenders under moving highlights, curved the bonnet seam, and shortened the projecting splitter corners. | Bumper to windscreen measures 29.13% of visible body length. The Rally reference measures 29.05%. |
| GT02. Cabin and side profile | Tapered the rear quarter glass, fitted its shared painted boundary, added satin roof trim, and gave the daylight glass reflections and a view-dependent dash and seat treatment. The lower door sweeps into a graphite sill. | Each rear quarter uses its original 216 triangles, split into 168 painted and 48 glazed triangles with 13 shared seam stations. |
| GT03. Wheels | Curved and beveled the turbine spokes, opened the tire bead, recessed the rotor and brought out the bronze front caliper. | 1,172 triangles per assembled wheel, up 15. All 490 wheel checks passed. |
| GT04. Paint and budget | Added the cobalt-violet factory colourway, tapered panel graphics and clearcoat. Prepared bases and fitted kits rebind their paint on load so saved colours, stickers and weathering still work. | The stock fixed and editable cars each use 19,387 visible triangles, up 87 from 19,300 (+0.45%). |

Coachwork, glass and wheel changes live in the Volt's `electric_*` model, mesh and shader files. The factory finish also updates the livery, weathering and prepared-car material code. All five Volt shadow meshes, both stock assemblies, 60 optional modules and their dependent presentation assets were rebuilt.

## Verification

The final geometry check passed 25,250 assertions. All 6,426 front bumper seam probes hit. Paint and kit rebinding passed 611 checks, weathering passed 1,210, and Garage paint transitions passed 158. The Garage and race passed on desktop Compatibility and Vulkan. The full prepared-asset check passed 1,188 assertions. The Volt livery check passed all 232. The all-car livery check also reported 32 preview mipmap failures affecting Hovercraft and Super Rally. Physical Android rendering and frame time have not been tested.

Selected commands run from the repository root:

```powershell
python build/volt-gt-review/first.py
python build/volt-gt-review/finish.py
python build/volt-gt-review/run.py integrated-fit res://../build/volt-gt-review/fit.gd --headless
python build/volt-gt-review/run.py counts res://../build/volt-gt-review/count.gd --headless
python build/volt-gt-review/run.py complete-livery res://tests/test_livery_patterns.gd --headless
python scripts/check_garage_previews.py
```
