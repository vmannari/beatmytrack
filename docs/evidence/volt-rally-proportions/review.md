# Volt front proportions

RP01 uses the stock Rally as the dimensional reference. Each measurement runs along the car's longitudinal axis from its foremost visible body vertex to the foremost windscreen glass vertex. Body length includes both bumpers. Dimensions include the game's body scale.

| Model | Body length | Bumper to windscreen | Share of body length | Front overhang |
| --- | ---: | ---: | ---: | ---: |
| Rally | 3.832 m | 1.113 m | 29.05% | 0.818 m |
| Previous Volt | 4.095 m | 0.991 m | 24.21% | 0.816 m |
| Revised Volt | 4.210 m | 1.226 m | 29.13% | 0.931 m |

RP02 extends the nose 115 mm ahead of the wheel opening, moves the windscreen base back 120 mm, and raises the low leading edge of the hood by 91 mm. The roof keeps its 45 mm lift. The flatter hood follows the same surface as the front lamps and upper bumper. [Garage profiles](profiles.jpg) and [front three-quarter view](front-three-quarter.png)

RP03 reduces the stock visible mesh from 19,326 to 19,300 triangles. Both fixed and editable cars give the same result. Each optional hood saves 12–14 triangles. The other 45 modules retain their counts.

## Verification

The model source is `game/vehicle/electric_nose.gd`. The Volt body shadow, shadow manifest, prepared car scenes and presentation images were refreshed. Generated caches for cars with shared livery dependencies were rebuilt as well.

```powershell
python build/volt-rally-proportions/run.py proportions res://../build/volt-rally-proportions/proportions.gd --headless
python build/volt-rally-proportions/run.py final-fit res://../build/volt-rally-proportions/fit.gd --headless
python build/volt-rally-proportions/run.py final-arch res://../build/volt-rally-proportions/clearance.gd --headless
python build/volt-rally-proportions/run.py final-joins res://../build/volt-rally-proportions/reduced-joins.gd --headless
python build/volt-rally-proportions/run.py wheel-kits res://tests/test_volt_body_kit_wheel_fit.gd --headless
python build/volt-rally-proportions/publish.py
python build/volt-rally-proportions/run.py actual-counts res://../build/volt-rally-proportions/count.gd --headless
```

All 21,664 geometry checks, 12 steering and suspension clearance checks, and 181 body-kit wheel checks passed. All 6,426 upper-bumper seam rays hit. The day and night light guides agreed at all 384 corners. The final Garage capture loaded the prepared Volt. The Garage and race passed eight checks on each desktop renderer, and the full prepared-asset preflight passed 1,188 checks. The previous Volt capture used the Garage's source fallback. Physical Android appearance and performance remain untested.
